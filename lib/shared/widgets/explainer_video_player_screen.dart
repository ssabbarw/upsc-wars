import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../core/providers/app_language_helpers.dart';
import '../../core/providers/home_page_video_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../features/home/providers/home_activation_journey_provider.dart';
import '../../features/home/widgets/get_started_card.dart';
import '../../l10n/l10n.dart';
import '../utils/youtube_thumb_cache.dart';

/// Opens [video] in the native full-screen in-app MP4 player when a `stream_url`
/// is configured, or falls back to launching `video_link` externally.
Future<void> openExplainerVideo(
  BuildContext context,
  WidgetRef ref,
  ExplainerVideoItem video, {
  VoidCallback? onOpenMoreVideos,
}) async {
  final isHindi = watchAppLanguage(ref) == 'hi';
  final streamUrl = video.effectiveStreamUrl(isHindi: isHindi);

  if (streamUrl != null) {
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ExplainerVideoPlayerScreen(
          video: video,
          streamUrl: streamUrl,
          isHindi: isHindi,
          onOpenMoreVideos: onOpenMoreVideos,
        ),
      ),
    );
    return;
  }

  // Backward-compatible fallback for YouTube links.
  final uri = Uri.tryParse(video.videoUrl);
  if (uri == null) return;
  ref.read(watchedExplainerVideosProvider.notifier).markWatched(video.id);
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Full-screen native MP4 player for UPSC Wars explainer & feature videos.
class ExplainerVideoPlayerScreen extends ConsumerStatefulWidget {
  const ExplainerVideoPlayerScreen({
    super.key,
    required this.video,
    required this.streamUrl,
    required this.isHindi,
    this.onOpenMoreVideos,
  });

  final ExplainerVideoItem video;
  final String streamUrl;
  final bool isHindi;
  final VoidCallback? onOpenMoreVideos;

  @override
  ConsumerState<ExplainerVideoPlayerScreen> createState() =>
      _ExplainerVideoPlayerScreenState();
}

class _ExplainerVideoPlayerScreenState
    extends ConsumerState<ExplainerVideoPlayerScreen> {
  late final VideoPlayerController _controller;
  bool _initialized = false;
  bool _hasError = false;
  bool _showControls = true;
  bool _muted = false;
  bool _ended = false;
  bool _markedWatched = false;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.streamUrl));
    _controller.addListener(_onPlayerUpdate);
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      await _controller.initialize();
      if (!mounted) return;
      setState(() => _initialized = true);
      await _controller.play();
      _scheduleHideControls();
    } on Object {
      if (!mounted) return;
      setState(() => _hasError = true);
    }
  }

  void _onPlayerUpdate() {
    if (!mounted || !_controller.value.isInitialized) return;
    final val = _controller.value;
    final dur = val.duration;
    if (dur > Duration.zero) {
      final progress = val.position.inMilliseconds / dur.inMilliseconds;
      if (!_markedWatched && progress >= 0.85) {
        _markedWatched = true;
        ref
            .read(watchedExplainerVideosProvider.notifier)
            .markWatched(widget.video.id);
      }
      final finished = val.isCompleted || progress >= 0.99;
      if (finished && !_ended) {
        _markedWatched = true;
        ref
            .read(watchedExplainerVideosProvider.notifier)
            .markWatched(widget.video.id);
        _hideTimer?.cancel();
        setState(() {
          _ended = true;
          _showControls = true;
        });
        return;
      }
    }
    setState(() {});
  }

  void _scheduleHideControls() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || _ended || !_controller.value.isPlaying) return;
      setState(() => _showControls = false);
    });
  }

  void _toggleControls() {
    if (_ended) return;
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHideControls();
  }

  Future<void> _togglePlayPause() async {
    if (!_initialized) return;
    if (_controller.value.isPlaying) {
      await _controller.pause();
      _hideTimer?.cancel();
      setState(() => _showControls = true);
    } else {
      if (_ended) {
        await _controller.seekTo(Duration.zero);
        setState(() => _ended = false);
      }
      await _controller.play();
      _scheduleHideControls();
    }
  }

  Future<void> _toggleMute() async {
    if (!_initialized) return;
    final next = !_muted;
    await _controller.setVolume(next ? 0 : 1);
    setState(() => _muted = next);
  }

  Future<void> _replay() async {
    await _controller.seekTo(Duration.zero);
    setState(() {
      _ended = false;
      _showControls = true;
    });
    await _controller.play();
    _scheduleHideControls();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller.removeListener(_onPlayerUpdate);
    unawaited(_controller.dispose());
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString();
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final journey = ref.watch(homeActivationJourneyProvider).asData?.value;
    // User has completed at least 1 test (including Daily CA) → do NOT offer demo.
    final hasDoneAnyTest =
        (journey?.demoOrFirstTestDone ?? false) ||
        (journey?.scoredAttempts ?? 0) > 0;
    final title = widget.video.effectiveTitle(isHindi: widget.isHindi);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Video / Poster / Error
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
                child: Center(
                  child: _hasError
                      ? _ErrorState(
                          onRetry: () {
                            setState(() => _hasError = false);
                            unawaited(_init());
                          },
                        )
                      : _initialized
                      ? AspectRatio(
                          aspectRatio: _controller.value.aspectRatio > 0
                              ? _controller.value.aspectRatio
                              : 9 / 16,
                          child: VideoPlayer(_controller),
                        )
                      : _LoadingPoster(posterUrl: widget.video.posterUrl),
                ),
              ),

              // Top bar (title + mute + close)
              if (_showControls || _ended || !_initialized)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.sm,
                      AppSpacing.md,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.72),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: title.isNotEmpty
                              ? Text(
                                  title,
                                  style: AppTextStyles.label().copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : const SizedBox.shrink(),
                        ),
                        if (_initialized && !_ended)
                          IconButton(
                            onPressed: () => unawaited(_toggleMute()),
                            icon: Icon(
                              _muted
                                  ? Icons.volume_off_rounded
                                  : Icons.volume_up_rounded,
                              color: Colors.white,
                            ),
                          ),
                        IconButton(
                          tooltip: context.l10n.commonDismiss,
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Center play/pause button
              if (_initialized && _showControls && !_ended)
                Center(
                  child: GestureDetector(
                    onTap: () => unawaited(_togglePlayPause()),
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.5),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Icon(
                        _controller.value.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 38,
                      ),
                    ),
                  ),
                ),

              // Bottom seek bar
              if (_initialized && _showControls && !_ended)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.72),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        VideoProgressIndicator(
                          _controller,
                          allowScrubbing: true,
                          colors: VideoProgressColors(
                            playedColor: AppColors.primary,
                            bufferedColor: Colors.white.withValues(alpha: 0.35),
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.18,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _fmt(_controller.value.position),
                              style: AppTextStyles.caption().copyWith(
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                            Text(
                              _fmt(_controller.value.duration),
                              style: AppTextStyles.caption().copyWith(
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

              // End-of-video overlay
              if (_ended)
                Container(
                  color: Colors.black.withValues(alpha: 0.78),
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.primary,
                            size: 48,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            hasDoneAnyTest
                                ? 'All set!'
                                : 'Ready to see it in action?',
                            textAlign: TextAlign.center,
                            style: AppTextStyles.h2().copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            hasDoneAnyTest
                                ? 'Head back to Home or explore more guides.'
                                : 'Try a quick 5-minute demo test to experience explanations, elimination & traps.',
                            textAlign: TextAlign.center,
                            style: AppTextStyles.bodySm().copyWith(
                              color: Colors.white.withValues(alpha: 0.78),
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          if (!hasDoneAnyTest) ...[
                            SizedBox(
                              height: 48,
                              child: FilledButton(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  unawaited(
                                    openGetStartedFromHome(context, ref),
                                  );
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  context.l10n.activationStartTest,
                                  style: AppTextStyles.label().copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                          ] else if (widget.onOpenMoreVideos != null) ...[
                            SizedBox(
                              height: 48,
                              child: FilledButton(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  widget.onOpenMoreVideos!();
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  'Watch more guides',
                                  style: AppTextStyles.label().copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                          ],
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              TextButton.icon(
                                onPressed: () => unawaited(_replay()),
                                icon: const Icon(
                                  Icons.replay_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                label: Text(
                                  'Replay',
                                  style: AppTextStyles.labelSm().copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: Text(
                                  hasDoneAnyTest
                                      ? context.l10n.commonDone
                                      : 'Explore on my own',
                                  style: AppTextStyles.labelSm().copyWith(
                                    color: Colors.white.withValues(alpha: 0.78),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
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

class _LoadingPoster extends StatelessWidget {
  const _LoadingPoster({this.posterUrl});

  final String? posterUrl;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        if (posterUrl != null && posterUrl!.isNotEmpty)
          CachedNetworkImage(
            cacheManager: youtubeThumbCacheManager,
            imageUrl: posterUrl!,
            fit: BoxFit.contain,
          ),
        const CircularProgressIndicator(color: AppColors.primary),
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
            'Could not load video',
            style: AppTextStyles.label().copyWith(color: Colors.white),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            onPressed: onRetry,
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
