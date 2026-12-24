import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/providers/app_language_helpers.dart';
import '../../core/providers/home_page_video_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../features/home/providers/home_activation_journey_provider.dart';
import '../../features/home/widgets/get_started_card.dart';
import '../../l10n/l10n.dart';
import '../utils/explainer_video_cache.dart';
import '../utils/youtube_thumb_cache.dart';

/// Opens [video] in the native full-screen in-app MP4 player when a `stream_url`
/// is configured, or falls back to launching `video_link` externally.
///
/// Returns what the user picked on the end screen ([ExplainerPlayerExit.startDemo] /
/// [ExplainerPlayerExit.moreVideos]), or null when they simply closed the player.
Future<ExplainerPlayerExit?> openExplainerVideo(
  BuildContext context,
  WidgetRef ref,
  ExplainerVideoItem video, {
  VoidCallback? onOpenMoreVideos,
  bool offerDemoOnExit = false,
  VideoPlayerController? existingController,
  String? demoSource,
}) async {
  final isHindi = watchAppLanguage(ref) == 'hi';
  final streamUrl = video.effectiveStreamUrl(isHindi: isHindi);

  if (streamUrl != null) {
    final exit = await Navigator.of(context, rootNavigator: true)
        .push<ExplainerPlayerExit>(
          PageRouteBuilder<ExplainerPlayerExit>(
            opaque: false,
            transitionDuration: const Duration(milliseconds: 280),
            reverseTransitionDuration: const Duration(milliseconds: 220),
            pageBuilder: (_, _, _) => ExplainerVideoPlayerScreen(
              video: video,
              streamUrl: streamUrl,
              isHindi: isHindi,
              onOpenMoreVideos: onOpenMoreVideos,
              offerDemoOnExit: offerDemoOnExit,
              existingController: existingController,
            ),
            transitionsBuilder: (_, animation, _, child) => FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOut,
              ),
              child: child,
            ),
          ),
        );
    if (!context.mounted) return null;
    switch (exit) {
      case ExplainerPlayerExit.startDemo:
        await openGetStartedFromHome(context, ref, source: demoSource);
      case ExplainerPlayerExit.moreVideos:
        onOpenMoreVideos?.call();
      case null:
        break;
    }
    return exit;
  }

  // Backward-compatible fallback for YouTube links.
  final uri = Uri.tryParse(video.videoUrl);
  if (uri == null) return null;
  ref.read(watchedExplainerVideosProvider.notifier).markWatched(video.id);
  await launchUrl(uri, mode: LaunchMode.externalApplication);
  return null;
}

/// Follow-up the user picked on the end screen; handled by the caller because
/// the player's own context is gone once it pops.
enum ExplainerPlayerExit { startDemo, moreVideos }

/// Full-screen native MP4 player for UPSC Wars explainer & feature videos.
class ExplainerVideoPlayerScreen extends ConsumerStatefulWidget {
  const ExplainerVideoPlayerScreen({
    super.key,
    required this.video,
    required this.streamUrl,
    required this.isHindi,
    this.onOpenMoreVideos,
    this.offerDemoOnExit = false,
    this.existingController,
  });

  final ExplainerVideoItem video;
  final String streamUrl;
  final bool isHindi;
  final VoidCallback? onOpenMoreVideos;

  /// True only for the primary onboarding video: its end screen may offer the
  /// demo test (when the user has done no test yet). Secondary/library videos
  /// never offer the demo.
  final bool offerDemoOnExit;

  /// Optional already-initialized controller handed off from the bottom sheet
  /// so entering fullscreen continues seamlessly without re-buffering.
  final VideoPlayerController? existingController;

  @override
  ConsumerState<ExplainerVideoPlayerScreen> createState() =>
      _ExplainerVideoPlayerScreenState();
}

class _ExplainerVideoPlayerScreenState
    extends ConsumerState<ExplainerVideoPlayerScreen> {
  VideoPlayerController? _controller;
  bool _ownsController = true;
  bool _initialized = false;
  bool _hasError = false;
  bool _showControls = true;
  bool _muted = false;
  bool _ended = false;
  bool _markedWatched = false;
  bool _wasPlaying = false;
  Offset _dragOffset = Offset.zero;
  bool _isDragging = false;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
    final handed = widget.existingController;
    if (handed != null && handed.value.isInitialized) {
      _controller = handed;
      _ownsController = false;
      _initialized = true;
      _muted = handed.value.volume == 0;
      handed.addListener(_onPlayerUpdate);
      unawaited(handed.play());
      unawaited(WakelockPlus.enable());
      _scheduleHideControls();
    } else {
      unawaited(_init());
    }
  }

  Future<void> _init() async {
    try {
      final c = await ExplainerVideoCache.createController(widget.streamUrl);
      if (!mounted) {
        unawaited(c.dispose());
        return;
      }
      _controller = c;
      _ownsController = true;
      c.addListener(_onPlayerUpdate);
      await c.initialize();
      if (!mounted) return;
      setState(() => _initialized = true);
      await c.play();
      unawaited(WakelockPlus.enable());
      _scheduleHideControls();
    } on Object {
      if (!mounted) return;
      setState(() => _hasError = true);
    }
  }

  Future<void> _retry() async {
    final old = _controller;
    old?.removeListener(_onPlayerUpdate);
    if (_ownsController) await old?.dispose();
    _controller = null;
    if (!mounted) return;
    setState(() {
      _hasError = false;
      _initialized = false;
    });
    await _init();
  }

  void _markWatched() {
    if (_markedWatched) return;
    _markedWatched = true;
    ref
        .read(watchedExplainerVideosProvider.notifier)
        .markWatched(widget.video.id);
  }

  void _onPlayerUpdate() {
    final c = _controller;
    if (!mounted || c == null || !c.value.isInitialized) return;
    final val = c.value;
    final dur = val.duration;
    if (dur > Duration.zero) {
      final progress = val.position.inMilliseconds / dur.inMilliseconds;
      if (progress >= 0.85) _markWatched();
      final finished = val.isCompleted || progress >= 0.995;
      if (finished && !_ended) {
        _markWatched();
        _hideTimer?.cancel();
        unawaited(WakelockPlus.disable());
        setState(() {
          _ended = true;
          _showControls = true;
        });
        return;
      }
    }
    if (val.isPlaying != _wasPlaying) {
      _wasPlaying = val.isPlaying;
      setState(() {});
    }
  }

  void _scheduleHideControls() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 2500), () {
      final c = _controller;
      if (!mounted || _ended || c == null || !c.value.isPlaying) return;
      setState(() => _showControls = false);
    });
  }

  void _onSurfaceTap() {
    if (!_initialized || _ended) return;
    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _scheduleHideControls();
    } else {
      _hideTimer?.cancel();
    }
  }

  Future<void> _togglePlayPause() async {
    final c = _controller;
    if (!_initialized || _ended || c == null) return;
    if (c.value.isPlaying) {
      await c.pause();
      _hideTimer?.cancel();
      setState(() => _showControls = true);
    } else {
      await c.play();
      setState(() => _showControls = true);
      _scheduleHideControls();
    }
  }

  Future<void> _seekBy(Duration delta) async {
    final c = _controller;
    if (!_initialized || c == null) return;
    final val = c.value;
    final targetMs = (val.position + delta).inMilliseconds.clamp(
      0,
      val.duration.inMilliseconds,
    );
    await c.seekTo(Duration(milliseconds: targetMs));
    setState(() => _showControls = true);
    _scheduleHideControls();
  }

  Future<void> _toggleMute() async {
    final c = _controller;
    if (!_initialized || c == null) return;
    final next = !_muted;
    await c.setVolume(next ? 0 : 1);
    setState(() => _muted = next);
    _scheduleHideControls();
  }

  Future<void> _replay() async {
    final c = _controller;
    if (c == null) return;
    await c.seekTo(Duration.zero);
    setState(() {
      _ended = false;
      _showControls = true;
    });
    await c.play();
    unawaited(WakelockPlus.enable());
    _scheduleHideControls();
  }

  void _close() => Navigator.of(context).pop();

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller?.removeListener(_onPlayerUpdate);
    if (_ownsController) unawaited(_controller?.dispose());
    unawaited(WakelockPlus.disable());
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final journey = ref.watch(homeActivationJourneyProvider).asData?.value;
    // User has completed at least 1 test (including Daily CA) → do NOT offer demo.
    // demoOrFirstTestDone (via countCompletedSessionsForActivation) already
    // excludes debug practice_demo_seed rows; raw scoredAttempts would count
    // those seeded attempts and wrongly suppress the demo prompt in debug.
    final hasDoneAnyTest = journey?.demoOrFirstTestDone ?? false;
    final showDemo = widget.offerDemoOnExit && !hasDoneAnyTest;
    final title = widget.video.effectiveTitle(isHindi: widget.isHindi);
    final chromeVisible =
        !_isDragging && (_showControls || _ended || !_initialized);
    final dragProgress = (_dragOffset.dy / 260).clamp(0.0, 1.0);
    final bgAlpha = (1.0 - dragProgress * 0.85).clamp(0.0, 1.0);
    final videoScale = (1.0 - dragProgress * 0.22).clamp(0.78, 1.0);
    final cornerRadius = 24.0 * dragProgress;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black.withValues(alpha: bgAlpha),
        body: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _onSurfaceTap,
              onVerticalDragStart: (_) {
                if (_ended) return;
                setState(() => _isDragging = true);
              },
              onVerticalDragUpdate: (d) {
                if (!_isDragging) return;
                final nextDy = (_dragOffset.dy + d.delta.dy).clamp(0.0, 600.0);
                final nextDx = _dragOffset.dx + d.delta.dx * 0.5;
                setState(() => _dragOffset = Offset(nextDx, nextDy));
              },
              onVerticalDragEnd: (d) {
                if (!_isDragging) return;
                final v = d.primaryVelocity ?? 0;
                if (_dragOffset.dy > 110 || v > 400) {
                  _close();
                } else {
                  setState(() {
                    _isDragging = false;
                    _dragOffset = Offset.zero;
                  });
                }
              },
              onVerticalDragCancel: () {
                if (!_isDragging) return;
                setState(() {
                  _isDragging = false;
                  _dragOffset = Offset.zero;
                });
              },
              child: AnimatedContainer(
                duration: _isDragging
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                transform: Matrix4.identity()
                  ..translateByDouble(_dragOffset.dx, _dragOffset.dy, 0, 1)
                  ..scaleByDouble(videoScale, videoScale, 1, 1),
                transformAlignment: Alignment.center,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(cornerRadius),
                  child: _hasError
                      ? Center(child: _ErrorState(onRetry: () => _retry()))
                      : _initialized && _controller != null
                      ? _VideoSurface(controller: _controller!)
                      : _LoadingPoster(posterUrl: widget.video.posterUrl),
                ),
              ),
            ),

            if (_initialized && _controller != null && !_ended && !_isDragging)
              Center(
                child: AnimatedOpacity(
                  opacity: _showControls ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _CenterCircleButton(
                          icon: _muted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          tooltip: _muted ? 'Unmute' : 'Mute',
                          onTap: () => unawaited(_toggleMute()),
                        ),
                        const SizedBox(width: AppSpacing.xl),
                        _CenterCircleButton(
                          icon: Icons.fullscreen_exit_rounded,
                          tooltip: 'Exit full screen',
                          onTap: _close,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            if (_initialized && _controller != null && !_ended && !_isDragging)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _BottomProgress(
                  controller: _controller!,
                  expanded: _showControls,
                  onTogglePlayPause: () => unawaited(_togglePlayPause()),
                  onBack10: () =>
                      unawaited(_seekBy(const Duration(seconds: -10))),
                  onForward10: () =>
                      unawaited(_seekBy(const Duration(seconds: 10))),
                  onScrubStart: () => _hideTimer?.cancel(),
                  onScrubEnd: _scheduleHideControls,
                ),
              ),

            if (_ended)
              Positioned.fill(
                child: _EndScreen(
                  showDemo: showDemo,
                  hasMoreVideos: widget.onOpenMoreVideos != null,
                  onReplay: () => unawaited(_replay()),
                  onStartDemo: () =>
                      Navigator.of(context).pop(ExplainerPlayerExit.startDemo),
                  onMoreVideos: () =>
                      Navigator.of(context).pop(ExplainerPlayerExit.moreVideos),
                  onClose: _close,
                ),
              ),

            // Above the end screen so close / watch again stay tappable.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedOpacity(
                opacity: chromeVisible ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: !chromeVisible,
                  child: _TopBar(
                    title: _ended ? '' : title,
                    showMute: false,
                    muted: _muted,
                    onMute: () => unawaited(_toggleMute()),
                    onClose: _close,
                    closeTooltip: context.l10n.commonDismiss,
                    onReplay: _ended && showDemo
                        ? () => unawaited(_replay())
                        : null,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fills the screen when the video roughly matches the screen shape; otherwise
/// letterboxes over a blurred, darkened copy of the same frames.
class _VideoSurface extends StatelessWidget {
  const _VideoSurface({required this.controller});

  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final videoSize = controller.value.size;
        final videoAr = controller.value.aspectRatio > 0
            ? controller.value.aspectRatio
            : 9 / 16;
        final screenAr = constraints.maxWidth / constraints.maxHeight;
        final ratio = videoAr / screenAr;
        final closeToScreen = ratio > 0.85 && ratio < 1.18;

        final w = videoSize.width > 0 ? videoSize.width : 1080.0;
        final h = videoSize.height > 0 ? videoSize.height : w / videoAr;
        Widget cover() => FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(width: w, height: h, child: VideoPlayer(controller)),
        );

        if (closeToScreen) return SizedBox.expand(child: cover());

        return Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 36, sigmaY: 36),
              child: cover(),
            ),
            ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
            Center(
              child: AspectRatio(
                aspectRatio: videoAr,
                child: VideoPlayer(controller),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.showMute,
    required this.muted,
    required this.onMute,
    required this.onClose,
    required this.closeTooltip,
    this.onReplay,
  });

  final String title;
  final bool showMute;
  final bool muted;
  final VoidCallback onMute;
  final VoidCallback onClose;
  final String closeTooltip;

  /// When set, shows a "Watch again" pill on the right.
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.55), Colors.transparent],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          child: Row(
            children: [
              _GlassIconButton(
                icon: Icons.close_rounded,
                tooltip: closeTooltip,
                onTap: onClose,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label().copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    shadows: const [
                      Shadow(color: Colors.black54, blurRadius: 8),
                    ],
                  ),
                ),
              ),
              if (showMute) ...[
                const SizedBox(width: AppSpacing.md),
                _GlassIconButton(
                  icon: muted
                      ? Icons.volume_off_rounded
                      : Icons.volume_up_rounded,
                  onTap: onMute,
                ),
              ],
              if (onReplay != null) ...[
                const SizedBox(width: AppSpacing.md),
                _WatchAgainPill(onTap: onReplay!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Material(
          color: Colors.white.withValues(alpha: 0.14),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, color: Colors.white, size: 22),
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }
}

class _CenterCircleButton extends StatelessWidget {
  const _CenterCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: ClipOval(
        child: Material(
          color: Colors.black.withValues(alpha: 0.65),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 64,
              height: 64,
              child: Icon(icon, color: Colors.white, size: 32),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomProgress extends StatefulWidget {
  const _BottomProgress({
    required this.controller,
    required this.expanded,
    required this.onTogglePlayPause,
    required this.onBack10,
    required this.onForward10,
    required this.onScrubStart,
    required this.onScrubEnd,
  });

  final VideoPlayerController controller;
  final bool expanded;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onBack10;
  final VoidCallback onForward10;
  final VoidCallback onScrubStart;
  final VoidCallback onScrubEnd;

  @override
  State<_BottomProgress> createState() => _BottomProgressState();
}

class _BottomProgressState extends State<_BottomProgress> {
  double? _dragMs;

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString();
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final expanded = widget.expanded;

    if (!expanded) {
      return SizedBox(
        height: 3,
        child: VideoProgressIndicator(
          widget.controller,
          allowScrubbing: false,
          padding: EdgeInsets.zero,
          colors: VideoProgressColors(
            playedColor: AppColors.primary,
            bufferedColor: Colors.white.withValues(alpha: 0.3),
            backgroundColor: Colors.white.withValues(alpha: 0.15),
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.lg,
        bottomInset + AppSpacing.md,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black.withValues(alpha: 0.65), Colors.transparent],
        ),
      ),
      child: ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: widget.controller,
        builder: (context, v, _) {
          final totalMs = v.duration.inMilliseconds.toDouble();
          final maxMs = totalMs > 0 ? totalMs : 1.0;
          final currentMs = (_dragMs ?? v.position.inMilliseconds.toDouble())
              .clamp(0.0, maxMs);
          final displayPos = Duration(milliseconds: currentMs.round());

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _fmt(displayPos),
                    style: AppTextStyles.caption().copyWith(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    _fmt(v.duration),
                    style: AppTextStyles.caption().copyWith(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  activeTrackColor: AppColors.primary,
                  inactiveTrackColor: Colors.white.withValues(alpha: 0.24),
                  thumbColor: Colors.white,
                  overlayColor: AppColors.primary.withValues(alpha: 0.25),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 7,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 18,
                  ),
                  trackShape: const RoundedRectSliderTrackShape(),
                ),
                child: SizedBox(
                  height: 36,
                  child: Slider(
                    value: currentMs,
                    min: 0,
                    max: maxMs,
                    onChangeStart: (val) {
                      widget.onScrubStart();
                      setState(() => _dragMs = val);
                    },
                    onChanged: (val) => setState(() => _dragMs = val),
                    onChangeEnd: (val) {
                      setState(() => _dragMs = null);
                      unawaited(
                        widget.controller.seekTo(
                          Duration(milliseconds: val.round()),
                        ),
                      );
                      widget.onScrubEnd();
                    },
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Tooltip(
                    message: 'Back 10 seconds',
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: widget.onBack10,
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            Icons.replay_10_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Material(
                    color: AppColors.primary,
                    shape: const CircleBorder(),
                    elevation: 2,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: widget.onTogglePlayPause,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(
                          v.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Tooltip(
                    message: 'Forward 10 seconds',
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: widget.onForward10,
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            Icons.forward_10_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EndScreen extends StatelessWidget {
  const _EndScreen({
    required this.showDemo,
    required this.hasMoreVideos,
    required this.onReplay,
    required this.onStartDemo,
    required this.onMoreVideos,
    required this.onClose,
  });

  final bool showDemo;
  final bool hasMoreVideos;
  final VoidCallback onReplay;
  final VoidCallback onStartDemo;
  final VoidCallback onMoreVideos;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final String eyebrow;
    final String headline;
    final String body;
    final String primaryLabel;
    final IconData primaryIcon;
    final VoidCallback onPrimary;
    final String? secondaryLabel;

    if (showDemo) {
      eyebrow = 'NEXT STEP';
      headline = 'Try it in 5 minutes';
      body = 'Take a short demo test now.';
      primaryLabel = 'Start';
      primaryIcon = Icons.play_arrow_rounded;
      onPrimary = onStartDemo;
      secondaryLabel = 'Maybe later';
    } else if (hasMoreVideos) {
      eyebrow = 'KEEP EXPLORING';
      headline = 'There’s more to discover';
      body =
          'Short walkthroughs of the features most aspirants miss. '
          'Each one is under a minute.';
      primaryLabel = 'Watch more guides';
      primaryIcon = Icons.video_library_rounded;
      onPrimary = onMoreVideos;
      secondaryLabel = 'Back to home';
    } else {
      eyebrow = 'ALL SET';
      headline = 'You’re ready to go';
      body = 'Jump back in and make today’s practice count.';
      primaryLabel = 'Continue';
      primaryIcon = Icons.arrow_forward_rounded;
      onPrimary = onClose;
      secondaryLabel = null;
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: Stack(
        fit: StackFit.expand,
        children: [
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.35),
                    Colors.black.withValues(alpha: 0.55),
                    Colors.black.withValues(alpha: 0.9),
                  ],
                  stops: const [0, 0.45, 1],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 64),
                Expanded(
                  child: Center(
                    child: showDemo
                        ? const SingleChildScrollView(
                            padding: EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                            ),
                            child: _ExplanationHighlights(),
                          )
                        : _ReplayButton(onTap: onReplay),
                  ),
                ),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 24, end: 0),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  builder: (context, dy, child) =>
                      Transform.translate(offset: Offset(0, dy), child: child),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          eyebrow,
                          style: AppTextStyles.caption().copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          headline,
                          style: AppTextStyles.h2().copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          body,
                          style: AppTextStyles.bodySm().copyWith(
                            color: Colors.white.withValues(alpha: 0.75),
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        SizedBox(
                          height: 54,
                          child: FilledButton.icon(
                            onPressed: onPrimary,
                            icon: Icon(primaryIcon, size: 22),
                            label: Text(
                              primaryLabel,
                              style: AppTextStyles.label().copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                        if (secondaryLabel != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          SizedBox(
                            height: 48,
                            child: TextButton(
                              onPressed: onClose,
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white.withValues(
                                  alpha: 0.75,
                                ),
                              ),
                              child: Text(
                                secondaryLabel,
                                style: AppTextStyles.label().copyWith(
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WatchAgainPill extends StatelessWidget {
  const _WatchAgainPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Material(
          color: Colors.white.withValues(alpha: 0.14),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 10,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.replay_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Watch again',
                    style: AppTextStyles.labelSm().copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What every question's explanation contains, shown above the demo CTA.
class _ExplanationHighlights extends StatelessWidget {
  const _ExplanationHighlights();

  static const _items = [
    (
      icon: Icons.fact_check_rounded,
      color: Color(0xFF4FC3F7),
      title: 'Statement analysis',
      subtitle: 'Why each statement is right or wrong',
    ),
    (
      icon: Icons.warning_amber_rounded,
      color: Color(0xFFFFB74D),
      title: 'UPSC traps',
      subtitle: 'The exact words designed to mislead you',
    ),
    (
      icon: Icons.filter_alt_rounded,
      color: Color(0xFF81C784),
      title: 'Elimination technique',
      subtitle: 'Narrow down options even when unsure',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Every question has a rich explanation',
                style: AppTextStyles.label().copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              for (var i = 0; i < _items.length; i++)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 380 + i * 120),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, child) => Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, 12 * (1 - t)),
                      child: child,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _items[i].color.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            _items[i].icon,
                            color: _items[i].color,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _items[i].title,
                                style: AppTextStyles.label().copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _items[i].subtitle,
                                style: AppTextStyles.caption().copyWith(
                                  color: Colors.white.withValues(alpha: 0.7),
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReplayButton extends StatelessWidget {
  const _ReplayButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.12),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
                width: 1.5,
              ),
            ),
            child: const Icon(
              Icons.replay_rounded,
              color: Colors.white,
              size: 32,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Watch again',
            style: AppTextStyles.labelSm().copyWith(
              color: Colors.white.withValues(alpha: 0.85),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingPoster extends StatelessWidget {
  const _LoadingPoster({this.posterUrl});

  final String? posterUrl;

  @override
  Widget build(BuildContext context) {
    final hasPoster = posterUrl != null && posterUrl!.isNotEmpty;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasPoster) ...[
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
            child: CachedNetworkImage(
              cacheManager: youtubeThumbCacheManager,
              imageUrl: posterUrl!,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          ColoredBox(color: Colors.black.withValues(alpha: 0.5)),
          CachedNetworkImage(
            cacheManager: youtubeThumbCacheManager,
            imageUrl: posterUrl!,
            fit: BoxFit.contain,
            errorWidget: (_, _, _) => const SizedBox.shrink(),
          ),
        ],
        const Center(
          child: SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              color: Colors.white,
              strokeWidth: 2.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 42,
            color: Colors.white.withValues(alpha: 0.7),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Couldn’t load the video',
            style: AppTextStyles.label().copyWith(color: Colors.white),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Check your connection and try again.',
            style: AppTextStyles.bodySm().copyWith(
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: onRetry,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
