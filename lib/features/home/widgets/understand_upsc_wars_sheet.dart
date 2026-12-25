import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/layout/system_insets.dart';
import '../../../core/providers/home_page_video_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../providers/home_activation_journey_provider.dart';
import 'get_started_card.dart';
import '../../../shared/utils/explainer_video_cache.dart';
import '../../../shared/utils/youtube_thumb_cache.dart';
import '../../../shared/widgets/explainer_home_flight.dart';
import '../../../shared/widgets/explainer_video_player_screen.dart';
import '../../../shared/widgets/free_app_flash_line.dart';

/// First-run "Understand UPSC Wars" sheet with the explainer video.
///
/// Can't be dismissed by scrim tap, drag or back — only by its own button.
/// On close the video flies into the Home explainer card. Completes once that
/// flight has landed, with true when the video was watched to the end.
Future<bool> showUnderstandUpscWarsSheet(
  BuildContext context, {
  required ExplainerVideoItem video,
  required bool isHindi,
  bool fromHomeCard = false,
  String source = 'home_card',
  int videoVersion = 0,
}) {
  final done = Completer<bool>();
  unawaited(
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isDismissible: true,
      enableDrag: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 480),
        reverseDuration: Duration(milliseconds: 340),
      ),
      builder: (_) => _UnderstandUpscWarsSheet(
        video: video,
        isHindi: isHindi,
        fromHomeCard: fromHomeCard,
        source: source,
        videoVersion: videoVersion,
        onDone: (watched) {
          if (!done.isCompleted) done.complete(watched);
        },
      ),
    ),
  );
  return done.future;
}

const _sheetRadius = 28.0;
const _videoRadius = 20.0;
final _cachedAspectRatios = <String, double>{};

class _SheetCopy {
  const _SheetCopy({
    required this.title,
    required this.later,
    required this.tapForSound,
    required this.nextStep,
    required this.demoTitle,
    required this.startDemo,
    required this.maybeLater,
    required this.begin,
    required this.watchAgain,
    required this.loadError,
    required this.retry,
    required this.back10,
    required this.forward10,
  });

  final String title;
  final String later;
  final String tapForSound;
  final String nextStep;
  final String demoTitle;
  final String startDemo;
  final String maybeLater;
  final String begin;
  final String watchAgain;
  final String loadError;
  final String retry;
  final String back10;
  final String forward10;

  static const en = _SheetCopy(
    title: 'How UPSC Wars will help you clear Prelims this year.',
    later: 'Later',
    tapForSound: 'Tap for sound',
    nextStep: 'NEXT STEP · 5 MIN',
    demoTitle: 'Try a short demo test now',
    startDemo: 'Start demo test',
    maybeLater: 'Maybe later',
    begin: 'Let’s begin',
    watchAgain: 'Watch again',
    loadError: 'Couldn’t load the video',
    retry: 'Retry',
    back10: 'Back 10 seconds',
    forward10: 'Forward 10 seconds',
  );

  static const hi = _SheetCopy(
    title:
        'समझते हैं कि UPSC Wars आपको इस साल Prelims पास करने में '
        'कैसे मदद करेगा।',
    later: 'बाद में',
    tapForSound: 'आवाज़ के लिए टैप करें',
    nextStep: 'अगला कदम · 5 मिनट',
    demoTitle: 'अब एक छोटा डेमो टेस्ट दीजिए',
    startDemo: 'डेमो टेस्ट शुरू करें',
    maybeLater: 'फिर कभी',
    begin: 'चलिए शुरू करें',
    watchAgain: 'फिर से देखें',
    loadError: 'वीडियो लोड नहीं हो सका',
    retry: 'फिर से कोशिश करें',
    back10: '10 सेकंड पीछे',
    forward10: '10 सेकंड आगे',
  );
}

class _UnderstandUpscWarsSheet extends ConsumerStatefulWidget {
  const _UnderstandUpscWarsSheet({
    required this.video,
    required this.isHindi,
    this.fromHomeCard = false,
    this.source = 'home_card',
    this.videoVersion = 0,
    required this.onDone,
  });

  final ExplainerVideoItem video;
  final bool isHindi;
  final bool fromHomeCard;
  final String source;
  final int videoVersion;
  final ValueChanged<bool> onDone;

  @override
  ConsumerState<_UnderstandUpscWarsSheet> createState() =>
      _UnderstandUpscWarsSheetState();
}

class _UnderstandUpscWarsSheetState
    extends ConsumerState<_UnderstandUpscWarsSheet> {
  _SheetCopy get _copy => widget.isHindi ? _SheetCopy.hi : _SheetCopy.en;
  String get _lang => widget.isHindi ? 'hi' : 'en';
  final _loggedMilestones = <int>{};
  bool _loggedUnmute = false;
  final _sheetKey = GlobalKey();
  final _videoKey = GlobalKey();
  VideoPlayerController? _controller;
  Animation<double>? _routeAnimation;
  bool _initialized = false;
  bool _hasError = false;
  bool _muted = true;
  bool _ended = false;
  bool _markedWatched = false;
  bool _closing = false;
  bool _closeVisible = false;
  bool _restartedForSound = false;
  bool _wasPlaying = false;
  bool _incomingFlight = false;
  bool _showControls = true;
  Timer? _closeRevealTimer;
  Timer? _hideControlsTimer;

  String? get _streamUrl =>
      widget.video.effectiveStreamUrl(isHindi: widget.isHindi);

  @override
  void initState() {
    super.initState();
    _muted = !widget.fromHomeCard;
    unawaited(
      Analytics.track(
        ref,
        ExplainerSheetShownEvent(
          source: widget.source,
          language: _lang,
          videoId: widget.video.id,
          videoVersion: widget.videoVersion,
        ),
      ),
    );
    _incomingFlight = widget.fromHomeCard && ExplainerHomeFlight.hasTarget;
    if (_incomingFlight) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final destRect = _finalVideoRect();
        if (destRect == null) {
          setState(() => _incomingFlight = false);
          return;
        }
        unawaited(
          ExplainerHomeFlight.flyFromTarget(
            context: context,
            destinationRect: destRect,
            destinationRadius: _videoRadius,
            imageUrl: _posterUrl(),
          ).whenComplete(() {
            if (mounted) setState(() => _incomingFlight = false);
          }),
        );
      });
    }
    // Give the video a few seconds to hook them before offering an exit.
    _closeRevealTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _closeVisible = true);
    });
    if (_streamUrl != null) {
      unawaited(_init());
    } else {
      _closeVisible = true;
    }
  }

  Future<void> _init() async {
    final url = _streamUrl!;
    try {
      final warm = ExplainerVideoCache.takePrewarmed(url);
      final VideoPlayerController c;
      if (warm != null) {
        c = warm.controller;
        _controller = c..addListener(_onPlayerUpdate);
        if (!c.value.isInitialized) await warm.init;
      } else {
        c = await ExplainerVideoCache.createController(url);
        if (!mounted) {
          unawaited(c.dispose());
          return;
        }
        _controller = c..addListener(_onPlayerUpdate);
        await c.initialize();
      }
      if (!mounted) return;
      if (c.value.aspectRatio > 0) {
        _cachedAspectRatios[url] = c.value.aspectRatio;
      }
      // Home-card opens start with sound. Mute only if this sheet was opened
      // without [fromHomeCard].
      await c.setVolume(_muted ? 0 : 1);
      setState(() => _initialized = true);
      await c.play();
      unawaited(WakelockPlus.enable());
      _scheduleHideControls();
    } on Object {
      if (!mounted) return;
      unawaited(
        Analytics.track(
          ref,
          ExplainerVideoLoadFailedEvent(
            stage: 'player_init',
            language: _lang,
            videoId: widget.video.id,
          ),
        ),
      );
      setState(() {
        _hasError = true;
        _closeVisible = true;
      });
    }
  }

  Future<void> _retry() async {
    final old = _controller;
    _controller = null;
    old?.removeListener(_onPlayerUpdate);
    await old?.dispose();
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
    final v = c.value;
    if (v.duration > Duration.zero) {
      final progress = v.position.inMilliseconds / v.duration.inMilliseconds;
      for (final pct in const [25, 50, 85]) {
        if (progress >= pct / 100 && _loggedMilestones.add(pct)) {
          unawaited(
            Analytics.track(
              ref,
              ExplainerVideoProgressEvent(
                milestonePct: pct,
                source: widget.source,
                language: _lang,
                videoId: widget.video.id,
              ),
            ),
          );
        }
      }
      if (progress >= 0.85) _markWatched();
      if ((v.isCompleted || progress >= 0.995) && !_ended) {
        _markWatched();
        unawaited(WakelockPlus.disable());
        HapticFeedback.mediumImpact();
        setState(() {
          _ended = true;
          _closeVisible = true;
        });
        return;
      }
    }
    if (v.isPlaying != _wasPlaying) {
      _wasPlaying = v.isPlaying;
      setState(() {});
    }
  }

  void _scheduleHideControls() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(milliseconds: 2500), () {
      final c = _controller;
      if (!mounted || _ended || c == null || !c.value.isPlaying) return;
      setState(() => _showControls = false);
    });
  }

  Future<void> _onVideoTap() async {
    final c = _controller;
    if (c == null || !_initialized) return;
    if (_ended) return _replay();
    if (_muted) {
      _trackUnmute(c.value.position.inSeconds);
      await c.setVolume(1);
      // First unmute early on: rewind so they hear the story from the top.
      if (!_restartedForSound && c.value.position.inSeconds < 15) {
        _restartedForSound = true;
        await c.seekTo(Duration.zero);
      }
      if (!c.value.isPlaying) await c.play();
      setState(() {
        _muted = false;
        _showControls = true;
      });
      _scheduleHideControls();
      return;
    }
    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _scheduleHideControls();
    } else {
      _hideControlsTimer?.cancel();
    }
  }

  Future<void> _togglePlayPause() async {
    final c = _controller;
    if (c == null || !_initialized) return;
    if (_ended) return _replay();
    if (c.value.isPlaying) {
      await c.pause();
      _hideControlsTimer?.cancel();
      setState(() => _showControls = true);
    } else {
      await c.play();
      setState(() => _showControls = true);
      _scheduleHideControls();
    }
  }

  Future<void> _seekBy(Duration delta) async {
    final c = _controller;
    if (c == null || !_initialized) return;
    final val = c.value;
    final targetMs = (val.position + delta).inMilliseconds.clamp(
      0,
      val.duration.inMilliseconds,
    );
    await c.seekTo(Duration(milliseconds: targetMs));
    if (_ended && targetMs < val.duration.inMilliseconds) {
      setState(() => _ended = false);
    }
    setState(() => _showControls = true);
    _scheduleHideControls();
  }

  void _trackUnmute(int positionSec) {
    if (_loggedUnmute) return;
    _loggedUnmute = true;
    unawaited(
      Analytics.track(
        ref,
        ExplainerVideoUnmutedEvent(
          source: widget.source,
          language: _lang,
          positionSec: positionSec,
        ),
      ),
    );
  }

  int _watchedPct() {
    final c = _controller;
    if (c == null ||
        !c.value.isInitialized ||
        c.value.duration <= Duration.zero) {
      return 0;
    }
    return ((c.value.position.inMilliseconds /
                c.value.duration.inMilliseconds) *
            100)
        .round()
        .clamp(0, 100);
  }

  Future<void> _toggleMute() async {
    final c = _controller;
    if (c == null || !_initialized) return;
    final next = !_muted;
    if (!next) _trackUnmute(c.value.position.inSeconds);
    await c.setVolume(next ? 0 : 1);
    setState(() => _muted = next);
  }

  Future<void> _replay() async {
    final c = _controller;
    if (c == null) return;
    await c.seekTo(Duration.zero);
    await c.setVolume(1);
    setState(() {
      _ended = false;
      _muted = false;
    });
    await c.play();
    unawaited(WakelockPlus.enable());
  }

  Future<void> _openFullScreen() async {
    final c = _controller;
    if (c != null && _muted) {
      await c.setVolume(1);
      setState(() => _muted = false);
    }
    if (!mounted) return;
    final exit = await openExplainerVideo(
      context,
      ref,
      widget.video,
      offerDemoOnExit: true,
      existingController: c,
      demoSource: 'explainer_fullscreen',
    );
    if (!mounted) return;
    if (exit == ExplainerPlayerExit.startDemo) {
      unawaited(
        Analytics.track(
          ref,
          ExplainerEndCtaClickedEvent(
            action: 'start_demo',
            fromFullscreen: true,
            language: _lang,
          ),
        ),
      );
      unawaited(
        Analytics.track(
          ref,
          const DemoTestAttemptedEvent(source: 'explainer_fullscreen'),
        ),
      );
      _closing = true;
      Navigator.of(context).pop();
      widget.onDone(true);
      return;
    }
    // Only mark ended if the video actually finished in fullscreen; otherwise
    // keep playing seamlessly in the bottom sheet.
    if (c != null && c.value.isInitialized) {
      final v = c.value;
      final finished =
          v.isCompleted ||
          (v.duration > Duration.zero &&
              v.position.inMilliseconds / v.duration.inMilliseconds >= 0.995);
      if (finished) {
        _markedWatched = true;
        setState(() {
          _ended = true;
          _closeVisible = true;
        });
      } else {
        setState(() => _ended = false);
      }
    }
  }

  Future<void> _startDemo() async {
    if (_closing) return;
    _closing = true;
    unawaited(
      Analytics.track(
        ref,
        ExplainerEndCtaClickedEvent(
          action: 'start_demo',
          fromFullscreen: false,
          language: _lang,
        ),
      ),
    );
    unawaited(
      Analytics.track(
        ref,
        const DemoTestAttemptedEvent(source: 'explainer_sheet'),
      ),
    );
    HapticFeedback.selectionClick();
    await _controller?.pause();
    if (!mounted) return;
    final rootNav = Navigator.of(context, rootNavigator: true);
    rootNav.pop();
    widget.onDone(true);
    if (rootNav.context.mounted) {
      await openGetStartedFromHome(
        rootNav.context,
        ref,
        source: 'explainer_sheet',
      );
    }
  }

  Future<void> _close({String? endCtaAction}) async {
    if (_closing) return;
    _closing = true;
    if (endCtaAction != null) {
      unawaited(
        Analytics.track(
          ref,
          ExplainerEndCtaClickedEvent(
            action: endCtaAction,
            fromFullscreen: false,
            language: _lang,
          ),
        ),
      );
    } else {
      unawaited(
        Analytics.track(
          ref,
          ExplainerSheetDismissedEvent(
            method: 'later_button',
            watchedPct: _watchedPct(),
            source: widget.source,
            language: _lang,
          ),
        ),
      );
    }
    HapticFeedback.selectionClick();
    await _controller?.pause();
    final watched = _ended || _markedWatched;

    // Home scrolls behind the barrier so the landing card is on screen.
    await ExplainerHomeFlight.revealTarget();
    if (!mounted) {
      widget.onDone(watched);
      return;
    }

    final flight = ExplainerHomeFlight.fly(
      context: context,
      sourceKey: _videoKey,
      sourceRadius: _videoRadius,
      imageUrl: _posterUrl(),
    );
    Navigator.of(context).pop();
    await flight;
    widget.onDone(watched);
  }

  String? _posterUrl() {
    final poster = widget.video.posterUrl;
    if (poster != null && poster.isNotEmpty) return poster;
    final url = widget.video.videoUrl;
    if (url.isEmpty) return null;
    return ref.read(youtubeThumbMetaProvider(url)).asData?.value?.imageUrl;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final anim = ModalRoute.of(context)?.animation;
    if (anim != _routeAnimation) {
      _routeAnimation?.removeStatusListener(_onRouteStatus);
      _routeAnimation = anim;
      _routeAnimation?.addStatusListener(_onRouteStatus);
    }
  }

  void _onRouteStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse && !_closing && mounted) {
      // User dragged the sheet down to dismiss: fire the hero flight from
      // where the video currently sits back into the Home card.
      _closing = true;
      unawaited(
        Analytics.track(
          ref,
          ExplainerSheetDismissedEvent(
            method: 'drag_or_scrim',
            watchedPct: _watchedPct(),
            source: widget.source,
            language: _lang,
          ),
        ),
      );
      unawaited(_controller?.pause());
      final watched = _ended || _markedWatched;
      unawaited(
        ExplainerHomeFlight.fly(
          context: context,
          sourceKey: _videoKey,
          sourceRadius: _videoRadius,
          imageUrl: _posterUrl(),
        ).whenComplete(() => widget.onDone(watched)),
      );
    }
  }

  /// Computes where `_videoKey` will rest on screen once the sheet finishes
  /// sliding up, unaffected by the modal's current slide offset.
  Rect? _finalVideoRect() {
    final sheetBox = _sheetKey.currentContext?.findRenderObject() as RenderBox?;
    final videoBox = _videoKey.currentContext?.findRenderObject() as RenderBox?;
    if (sheetBox == null ||
        videoBox == null ||
        !sheetBox.hasSize ||
        !videoBox.hasSize) {
      return null;
    }
    final localInSheet = videoBox.localToGlobal(
      Offset.zero,
      ancestor: sheetBox,
    );
    final screenH = MediaQuery.sizeOf(context).height;
    final sheetFinalTop = screenH - sheetBox.size.height;
    return Offset(localInSheet.dx, sheetFinalTop + localInSheet.dy) &
        videoBox.size;
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_onRouteStatus);
    _closeRevealTimer?.cancel();
    _hideControlsTimer?.cancel();
    _controller?.removeListener(_onPlayerUpdate);
    unawaited(_controller?.dispose());
    unawaited(WakelockPlus.disable());
    // Route removed some other way (deep link etc.) — don't leave Home waiting.
    if (!_closing) widget.onDone(_markedWatched);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final videoUrl = widget.video.videoUrl;
    final meta = videoUrl.isEmpty
        ? null
        : ref.watch(youtubeThumbMetaProvider(videoUrl)).asData?.value;
    final posterUrl = (widget.video.posterUrl?.isNotEmpty ?? false)
        ? widget.video.posterUrl
        : meta?.imageUrl;

    final c = _controller;
    final double aspectRatio;
    if (_initialized && c != null && c.value.aspectRatio > 0) {
      aspectRatio = c.value.aspectRatio;
    } else if (_streamUrl != null &&
        _cachedAspectRatios.containsKey(_streamUrl)) {
      aspectRatio = _cachedAspectRatios[_streamUrl]!;
    } else {
      final portrait = switch (widget.video.orientation) {
        HomePageVideoOrientation.portrait => true,
        HomePageVideoOrientation.landscape => false,
        HomePageVideoOrientation.auto =>
          meta?.isPortrait ??
              (videoUrl.isEmpty ? true : isYoutubeShortsUrl(videoUrl)),
      };
      aspectRatio = portrait ? 9 / 19.5 : 16 / 9;
    }

    final glow = AppColors.primary.withValues(alpha: isDark ? 0.20 : 0.09);
    final screenH = MediaQuery.sizeOf(context).height;
    final topInset = MediaQuery.paddingOf(context).top;
    final sheetH = (screenH - topInset - 8).clamp(0.0, screenH * 0.86);

    return SizedBox(
      key: _sheetKey,
      height: sheetH,
      width: double.infinity,
      child: Material(
        color: scheme.surface,
        clipBehavior: Clip.antiAlias,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(_sheetRadius),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.center,
              colors: [Color.alphaBlend(glow, scheme.surface), scheme.surface],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              sheetBottomPadding(context, base: AppSpacing.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                _Staggered(
                  index: 0,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          _copy.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.h3().copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      if (!_ended) ...[
                        const SizedBox(width: AppSpacing.md),
                        AnimatedOpacity(
                          opacity: _closeVisible ? 1 : 0,
                          duration: const Duration(milliseconds: 400),
                          child: IgnorePointer(
                            ignoring: !_closeVisible,
                            child: TextButton(
                              onPressed: () => unawaited(_close()),
                              style: TextButton.styleFrom(
                                foregroundColor: scheme.onSurfaceVariant,
                                backgroundColor: scheme.onSurface.withValues(
                                  alpha: isDark ? 0.10 : 0.06,
                                ),
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                _copy.later,
                                style: AppTextStyles.labelSm().copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: _Staggered(
                    index: 1,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isPortraitFrame = aspectRatio < 1;
                        final bezelPad = isPortraitFrame ? 6.0 : 0.0;
                        final outerRadius = isPortraitFrame
                            ? 30.0
                            : _videoRadius;
                        final innerRadius = isPortraitFrame
                            ? 24.0
                            : _videoRadius;
                        final w = (constraints.maxHeight * aspectRatio).clamp(
                          0.0,
                          constraints.maxWidth,
                        );
                        final h = w / aspectRatio;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            Center(
                              child: Opacity(
                                opacity: _incomingFlight ? 0 : 1,
                                child: AnimatedContainer(
                                  key: _videoKey,
                                  duration: const Duration(milliseconds: 320),
                                  curve: Curves.easeOutCubic,
                                  width: w,
                                  height: h,
                                  padding: EdgeInsets.all(bezelPad),
                                  decoration: BoxDecoration(
                                    color: isPortraitFrame
                                        ? const Color(0xFF141619)
                                        : null,
                                    borderRadius: BorderRadius.circular(
                                      outerRadius,
                                    ),
                                    border: Border.all(
                                      color: isPortraitFrame
                                          ? (isDark
                                                ? const Color(0xFF3A3F47)
                                                : const Color(0xFFC8CDD3))
                                          : (isDark
                                                ? Colors.white.withValues(
                                                    alpha: 0.14,
                                                  )
                                                : Colors.black.withValues(
                                                    alpha: 0.10,
                                                  )),
                                      width: 1.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: isDark ? 0.44 : 0.18,
                                        ),
                                        blurRadius: 28,
                                        offset: const Offset(0, 12),
                                      ),
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: isDark ? 0.22 : 0.08,
                                        ),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      innerRadius,
                                    ),
                                    child: _buildVideo(posterUrl),
                                  ),
                                ),
                              ),
                            ),
                            if (!_ended && _initialized && c != null)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: AnimatedOpacity(
                                  opacity: _showControls ? 1 : 0,
                                  duration: const Duration(milliseconds: 200),
                                  child: IgnorePointer(
                                    ignoring: !_showControls,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(18),
                                      child: _SheetVideoControls(
                                        copy: _copy,
                                        controller: c,
                                        onTogglePlayPause: () =>
                                            unawaited(_togglePlayPause()),
                                        onBack10: () => unawaited(
                                          _seekBy(const Duration(seconds: -10)),
                                        ),
                                        onForward10: () => unawaited(
                                          _seekBy(const Duration(seconds: 10)),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                FreeAppFlashLine(
                  isHindi: widget.isHindi,
                  color: isDark
                      ? AppColors.primaryLight
                      : AppColors.primaryDark,
                ),
                if (_ended) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Builder(
                    builder: (context) {
                      final journey = ref
                          .watch(homeActivationJourneyProvider)
                          .asData
                          ?.value;
                      final showDemo = !(journey?.demoOrFirstTestDone ?? false);
                      return _FinishedActions(
                        key: const ValueKey('finished'),
                        copy: _copy,
                        showDemo: showDemo,
                        onStartDemo: () => unawaited(_startDemo()),
                        onBegin: () => unawaited(
                          _close(
                            endCtaAction: showDemo
                                ? 'maybe_later'
                                : 'lets_begin',
                          ),
                        ),
                        onReplay: c == null
                            ? null
                            : () {
                                unawaited(
                                  Analytics.track(
                                    ref,
                                    ExplainerEndCtaClickedEvent(
                                      action: 'watch_again',
                                      fromFullscreen: false,
                                      language: _lang,
                                    ),
                                  ),
                                );
                                unawaited(_replay());
                              },
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVideo(String? posterUrl) {
    final c = _controller;
    if (c == null) {
      // YouTube-only config: no inline stream, hand off to the external player.
      return _PosterTap(
        posterUrl: posterUrl,
        onTap: () => unawaited(_openFullScreen()),
      );
    }
    if (_hasError) {
      return _InlineError(copy: _copy, onRetry: () => unawaited(_retry()));
    }
    if (!_initialized) return _InlineLoading(posterUrl: posterUrl);

    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => unawaited(_onVideoTap()),
          child: FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: c.value.size.width > 0 ? c.value.size.width : 1080,
              height: c.value.size.height > 0 ? c.value.size.height : 1920,
              child: VideoPlayer(c),
            ),
          ),
        ),
        if (_ended)
          Positioned.fill(
            child: GestureDetector(
              onTap: () => unawaited(_replay()),
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.45),
                child: const Center(
                  child: _GlassCircle(icon: Icons.replay_rounded, size: 60),
                ),
              ),
            ),
          ),
        if (!_ended)
          Center(
            child: AnimatedOpacity(
              opacity: _showControls ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: !_showControls,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _GlassIconButton(
                      icon: _muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      size: 64,
                      iconSize: 32,
                      onTap: () => unawaited(_toggleMute()),
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    _GlassIconButton(
                      icon: Icons.fullscreen_rounded,
                      size: 64,
                      iconSize: 32,
                      onTap: () => unawaited(_openFullScreen()),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_muted && !_ended)
          Positioned(
            left: 0,
            right: 0,
            bottom: _showControls ? 112 : AppSpacing.lg,
            child: Center(
              child: _TapForSoundPill(
                label: _copy.tapForSound,
                onTap: () => unawaited(_onVideoTap()),
              ),
            ),
          ),
        if (!_ended && !_showControls)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SizedBox(
              height: 3,
              child: VideoProgressIndicator(
                c,
                allowScrubbing: false,
                padding: EdgeInsets.zero,
                colors: VideoProgressColors(
                  playedColor: AppColors.primary,
                  bufferedColor: Colors.white.withValues(alpha: 0.3),
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fades + slides children in one after another as the sheet rises.
class _Staggered extends StatelessWidget {
  const _Staggered({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + index * 90),
      curve: Interval(index * 0.12, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}

class _FinishedActions extends StatelessWidget {
  const _FinishedActions({
    super.key,
    required this.copy,
    required this.showDemo,
    required this.onStartDemo,
    required this.onBegin,
    required this.onReplay,
  });

  final _SheetCopy copy;
  final bool showDemo;
  final VoidCallback onStartDemo;
  final VoidCallback onBegin;
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (showDemo) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            copy.nextStep,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption().copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            copy.demoTitle,
            textAlign: TextAlign.center,
            style: AppTextStyles.h3().copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: onStartDemo,
              icon: const Icon(Icons.play_arrow_rounded, size: 22),
              label: Text(
                copy.startDemo,
                style: AppTextStyles.label().copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: onBegin,
            child: Text(
              copy.maybeLater,
              style: AppTextStyles.labelSm().copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 54,
          child: FilledButton.icon(
            onPressed: onBegin,
            icon: const Icon(Icons.arrow_forward_rounded, size: 22),
            iconAlignment: IconAlignment.end,
            label: Text(
              copy.begin,
              style: AppTextStyles.label().copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        if (onReplay != null)
          TextButton.icon(
            onPressed: onReplay,
            icon: Icon(
              Icons.replay_rounded,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
            label: Text(
              copy.watchAgain,
              style: AppTextStyles.labelSm().copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

class _TapForSoundPill extends StatefulWidget {
  const _TapForSoundPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_TapForSoundPill> createState() => _TapForSoundPillState();
}

class _TapForSoundPillState extends State<_TapForSoundPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween(
        begin: 1.0,
        end: 1.06,
      ).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
      child: GestureDetector(
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.volume_off_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    widget.label,
                    style: AppTextStyles.labelSm().copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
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

class _GlassCircle extends StatelessWidget {
  const _GlassCircle({required this.icon, required this.size});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.2),
            border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
          ),
          child: Icon(icon, color: Colors.white, size: size * 0.58),
        ),
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    required this.icon,
    required this.onTap,
    this.size = 36,
    this.iconSize = 20,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: Material(
        color: Colors.black.withValues(alpha: 0.65),
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, color: Colors.white, size: iconSize),
          ),
        ),
      ),
    );
  }
}

class _PosterTap extends StatelessWidget {
  const _PosterTap({required this.posterUrl, required this.onTap});

  final String? posterUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _Poster(url: posterUrl),
          ColoredBox(color: Colors.black.withValues(alpha: 0.25)),
          const Center(
            child: _GlassCircle(icon: Icons.play_arrow_rounded, size: 68),
          ),
        ],
      ),
    );
  }
}

class _InlineLoading extends StatelessWidget {
  const _InlineLoading({required this.posterUrl});

  final String? posterUrl;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _Poster(url: posterUrl),
        ColoredBox(color: Colors.black.withValues(alpha: 0.35)),
        const Center(
          child: SizedBox(
            width: 32,
            height: 32,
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

class _InlineError extends StatelessWidget {
  const _InlineError({required this.copy, required this.onRetry});

  final _SheetCopy copy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.gray900,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.wifi_off_rounded,
              color: Colors.white.withValues(alpha: 0.7),
              size: 34,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              copy.loadError,
              style: AppTextStyles.label().copyWith(color: Colors.white),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
              child: Text(copy.retry),
            ),
          ],
        ),
      ),
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryDark, AppColors.primary],
        ),
      ),
    );
    if (url == null) return fallback;
    return CachedNetworkImage(
      cacheManager: youtubeThumbCacheManager,
      imageUrl: url!,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 200),
      placeholder: (_, _) => fallback,
      errorWidget: (_, _, _) => fallback,
    );
  }
}

class _SheetVideoControls extends StatefulWidget {
  const _SheetVideoControls({
    required this.copy,
    required this.controller,
    required this.onTogglePlayPause,
    required this.onBack10,
    required this.onForward10,
  });

  final _SheetCopy copy;
  final VideoPlayerController controller;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onBack10;
  final VoidCallback onForward10;

  @override
  State<_SheetVideoControls> createState() => _SheetVideoControlsState();
}

class _SheetVideoControlsState extends State<_SheetVideoControls> {
  double? _dragMs;

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString();
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withValues(alpha: 0.88),
            Colors.black.withValues(alpha: 0.52),
            Colors.transparent,
          ],
          stops: const [0, 0.6, 1],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.md,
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
                  children: [
                    Text(
                      _fmt(displayPos),
                      style: AppTextStyles.caption().copyWith(
                        color: Colors.white.withValues(alpha: 0.95),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [ui.FontFeature.tabularFigures()],
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3.5,
                          activeTrackColor: AppColors.primary,
                          inactiveTrackColor: Colors.white.withValues(
                            alpha: 0.3,
                          ),
                          thumbColor: Colors.white,
                          overlayColor: AppColors.primary.withValues(
                            alpha: 0.25,
                          ),
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6.5,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 15,
                          ),
                          trackShape: const RoundedRectSliderTrackShape(),
                        ),
                        child: SizedBox(
                          height: 30,
                          child: Slider(
                            value: currentMs,
                            min: 0,
                            max: maxMs,
                            onChangeStart: (val) =>
                                setState(() => _dragMs = val),
                            onChanged: (val) => setState(() => _dragMs = val),
                            onChangeEnd: (val) {
                              setState(() => _dragMs = null);
                              unawaited(
                                widget.controller.seekTo(
                                  Duration(milliseconds: val.round()),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    Text(
                      _fmt(v.duration),
                      style: AppTextStyles.caption().copyWith(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [ui.FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _ControlIconButton(
                      icon: Icons.replay_10_rounded,
                      tooltip: widget.copy.back10,
                      color: Colors.white,
                      onTap: widget.onBack10,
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
                          width: 44,
                          height: 44,
                          child: Icon(
                            v.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    _ControlIconButton(
                      icon: Icons.forward_10_rounded,
                      tooltip: widget.copy.forward10,
                      color: Colors.white,
                      onTap: widget.onForward10,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ControlIconButton extends StatelessWidget {
  const _ControlIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, color: color, size: 24),
          ),
        ),
      ),
    );
  }
}
