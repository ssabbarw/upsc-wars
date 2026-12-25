import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/analytics/analytics.dart';
import '../../core/analytics/analytics_events.dart';
import '../../core/providers/app_language_helpers.dart';
import '../../core/providers/prefs_provider.dart';
import '../../core/providers/home_page_video_provider.dart';
import '../../core/providers/understand_home_dismiss_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../features/home/widgets/understand_upsc_wars_sheet.dart';
import '../utils/youtube_thumb_cache.dart';
import '../utils/youtube_video_id.dart';
import '../../l10n/l10n.dart';
import 'explainer_home_flight.dart';
import 'skip_story_confirm_sheet.dart';

/// Video id + version keys already logged as [ExplainerHomeCardShownEvent]
/// this app run.
final _explainerHomeCardShownThisRun = <String>{};

/// Remote Config [homePageVideoRemoteConfigKey]: video card with dismiss.
///
/// Landscape videos get a full-width cover; portrait (Shorts) videos get a
/// tall thumbnail beside the text. `layout: compact` keeps the slim row.
class HomePageVideoBanner extends ConsumerWidget {
  const HomePageVideoBanner({
    super.key,
    required this.borderColor,
    this.onWatchedAndReturned,
    this.showCloseButton = true,
  });

  final Color borderColor;

  /// Called after the user finishes the primary video and the player returns.
  /// [celebrate] is true only when they came straight back to Home (no demo
  /// test / guides detour) — the caller shows the tick-and-collapse animation
  /// in that case, and retires the card silently otherwise.
  final void Function(int version, {required bool celebrate})?
  onWatchedAndReturned;

  /// False when the parent section already owns the close control.
  final bool showCloseButton;

  static void dismiss(WidgetRef ref, int version) {
    final key = UnderstandHomeDismissKeys.video(version);
    dismissUnderstandHomeItem(
      ref,
      key,
      afterPersist: (prefs, newCount) {
        // Mirror permanent strike onto the legacy version flag.
        if (newCount >= 2) {
          prefs.homePageVideoDismissedVersion = version;
        }
      },
    );
  }

  /// Skip-confirm sheet used by the video card and the Start here header.
  static Future<void> confirmDismiss(
    BuildContext context,
    WidgetRef ref, {
    required HomePageVideoPayload payload,
    void Function(int version, {required bool celebrate})? onWatchedAndReturned,
  }) async {
    Future<void> open({String source = 'home_card'}) async {
      final isHindi = watchAppLanguage(ref) == 'hi';
      final watched = await showUnderstandUpscWarsSheet(
        context,
        video: payload.primaryVideo,
        isHindi: isHindi,
        fromHomeCard: true,
        source: source,
        videoVersion: payload.version,
      );
      if (!context.mounted) return;
      if (watched) {
        onWatchedAndReturned?.call(payload.version, celebrate: true);
      }
    }

    final lang = watchAppLanguage(ref);
    final prefs = ref.read(prefsServiceProvider).asData?.value;
    final currentStrikes =
        prefs?.understandHomeDismissCount(
          UnderstandHomeDismissKeys.video(payload.version),
        ) ??
        0;
    final choice = await showSkipStoryConfirmSheet(
      context,
      duration: payload.primaryVideo.duration,
    );
    if (!context.mounted) return;
    unawaited(
      Analytics.track(
        ref,
        ExplainerSkipPromptActionEvent(
          choice: switch (choice) {
            SkipStoryChoice.watch => 'watch',
            SkipStoryChoice.hide => 'skip',
            null => 'dismissed',
          },
          language: lang,
          strikeCount: choice == SkipStoryChoice.hide
              ? currentStrikes + 1
              : currentStrikes,
        ),
      ),
    );
    switch (choice) {
      case SkipStoryChoice.watch:
        await open(source: 'skip_prompt_recovery');
      case SkipStoryChoice.hide:
        dismiss(ref, payload.version);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(homePageVideoVisibleProvider);

    return visible.when(
      loading: () => const SizedBox.shrink(),
      error: (Object _, StackTrace _) => const SizedBox.shrink(),
      data: (payload) {
        if (payload == null) return const SizedBox.shrink();
        Future<void> open({String source = 'home_card'}) async {
          final isHindi = watchAppLanguage(ref) == 'hi';
          final watched = await showUnderstandUpscWarsSheet(
            context,
            video: payload.primaryVideo,
            isHindi: isHindi,
            fromHomeCard: true,
            source: source,
            videoVersion: payload.version,
          );
          if (!context.mounted) return;
          if (watched) {
            onWatchedAndReturned?.call(payload.version, celebrate: true);
          }
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: _Entrance(
            child: _VideoCard(
              payload: payload,
              borderColor: borderColor,
              showCloseButton: showCloseButton,
              onOpen: () => unawaited(open()),
              onDismiss: () => unawaited(
                confirmDismiss(
                  context,
                  ref,
                  payload: payload,
                  onWatchedAndReturned: onWatchedAndReturned,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VideoCard extends HookConsumerWidget {
  const _VideoCard({
    required this.payload,
    required this.borderColor,
    required this.onOpen,
    required this.onDismiss,
    required this.showCloseButton,
  });

  final HomePageVideoPayload payload;
  final Color borderColor;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;
  final bool showCloseButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final pressed = useState(false);
    final thumbAsync = ref.watch(youtubeThumbMetaProvider(payload.videoUrl));
    final meta = thumbAsync.asData?.value;
    final imageUrl = payload.thumbnailUrl ?? meta?.imageUrl;
    final isPortrait = switch (payload.orientation) {
      HomePageVideoOrientation.landscape => false,
      HomePageVideoOrientation.portrait => true,
      HomePageVideoOrientation.auto =>
        meta?.isPortrait ?? isYoutubeShortsUrl(payload.videoUrl),
    };

    final isHindi = watchAppLanguage(ref) == 'hi';
    final primary = payload.primaryVideo;
    final shownKey = '${primary.id}|${payload.version}';
    useEffect(() {
      if (!_explainerHomeCardShownThisRun.add(shownKey)) return null;
      unawaited(
        Analytics.track(
          ref,
          ExplainerHomeCardShownEvent(
            language: isHindi ? 'hi' : 'en',
            videoId: primary.id,
            videoVersion: payload.version,
          ),
        ),
      );
      return null;
    }, [shownKey]);
    final title = primary.effectiveTitle(isHindi: isHindi);
    final rawMessage = primary.effectiveMessage(isHindi: isHindi);
    final message = rawMessage.isNotEmpty
        ? rawMessage
        : (title.isEmpty ? context.l10n.vbDefault : '');
    final rawCta = primary.effectiveCta(isHindi: isHindi);
    final cta = rawCta.isNotEmpty ? rawCta : context.l10n.vbWatch;

    Widget thumb({
      required double aspectRatio,
      required double playSize,
      double radius = AppRadius.md,
      bool overlayTitle = false,
    }) {
      return _FlightTarget(
        radius: radius,
        child: _VideoThumb(
          imageUrl: imageUrl,
          loading: imageUrl == null && thumbAsync.isLoading,
          aspectRatio: aspectRatio,
          isYoutube: extractYoutubeVideoId(payload.videoUrl) != null,
          duration: payload.duration,
          overlayTitle: overlayTitle && title.isNotEmpty ? title : null,
          playSize: playSize,
          radius: radius,
        ),
      );
    }

    final Widget body = switch (payload.layout) {
      HomePageVideoLayout.compact => _CompactLayout(
        isPortrait: isPortrait,
        message: message.isNotEmpty ? message : title,
        cta: cta,
        onOpen: onOpen,
        thumb: thumb,
        reserveCloseSpace: showCloseButton,
      ),
      HomePageVideoLayout.hero when isPortrait => _PortraitHero(
        title: title,
        message: message,
        cta: cta,
        onOpen: onOpen,
        thumb: thumb,
        reserveCloseSpace: showCloseButton,
      ),
      HomePageVideoLayout.hero => _LandscapeHero(
        message: message,
        cta: cta,
        onOpen: onOpen,
        thumb: thumb,
      ),
    };

    return AnimatedScale(
      scale: pressed.value ? 0.985 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: Material(
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          onHighlightChanged: (v) => pressed.value = v,
          child: Stack(
            children: [
              body,
              if (showCloseButton)
                Positioned(
                  top: AppSpacing.sm,
                  right: AppSpacing.sm,
                  child: _DismissButton(onPressed: onDismiss),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef _ThumbBuilder =
    Widget Function({
      required double aspectRatio,
      required double playSize,
      double radius,
      bool overlayTitle,
    });

/// Full-width 16:9 cover with the title on the scrim, message + CTA below.
class _LandscapeHero extends StatelessWidget {
  const _LandscapeHero({
    required this.message,
    required this.cta,
    required this.onOpen,
    required this.thumb,
  });

  final String message;
  final String cta;
  final VoidCallback onOpen;
  final _ThumbBuilder thumb;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        thumb(aspectRatio: 16 / 9, playSize: 56, radius: 0, overlayTitle: true),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (message.isNotEmpty) ...[
                Text(
                  message,
                  style: AppTextStyles.body().copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              _CtaButton(label: cta, onPressed: onOpen, expand: true),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tall 9:16 thumbnail on the left, title / message / CTA on the right.
class _PortraitHero extends StatelessWidget {
  const _PortraitHero({
    required this.title,
    required this.message,
    required this.cta,
    required this.onOpen,
    required this.thumb,
    required this.reserveCloseSpace,
  });

  final String title;
  final String message;
  final String cta;
  final VoidCallback onOpen;
  final _ThumbBuilder thumb;
  final bool reserveCloseSpace;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = scheme.primary.withValues(alpha: isDark ? 0.16 : 0.08);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(tint, scheme.surfaceContainerLow),
            scheme.surfaceContainerLow,
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final thumbW = (constraints.maxWidth * 0.36).clamp(100.0, 132.0);
          return Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                SizedBox(
                  width: thumbW,
                  child: thumb(aspectRatio: 9 / 16, playSize: 44),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: reserveCloseSpace ? AppSpacing.lg : 0,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (title.isNotEmpty) ...[
                          Text(
                            title,
                            style: AppTextStyles.h3().copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w800,
                              height: 1.25,
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                        if (message.isNotEmpty) ...[
                          Text(
                            message,
                            style: AppTextStyles.bodySm().copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.45,
                            ),
                            maxLines: 5,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        _CtaButton(label: cta, onPressed: onOpen),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Original slim row: small thumbnail, message, text button.
class _CompactLayout extends StatelessWidget {
  const _CompactLayout({
    required this.isPortrait,
    required this.message,
    required this.cta,
    required this.onOpen,
    required this.thumb,
    required this.reserveCloseSpace,
  });

  final bool isPortrait;
  final String message;
  final String cta;
  final VoidCallback onOpen;
  final _ThumbBuilder thumb;
  final bool reserveCloseSpace;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final thumbW = isPortrait
            ? (maxW * 0.22).clamp(64.0, 92.0)
            : (maxW * 0.34).clamp(104.0, 148.0);
        return Row(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
              ),
              child: SizedBox(
                width: thumbW,
                child: thumb(
                  aspectRatio: isPortrait ? 9 / 16 : 16 / 9,
                  playSize: (thumbW * 0.28).clamp(20.0, 32.0),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  reserveCloseSpace ? AppSpacing.xxl : AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      style: AppTextStyles.body(),
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: onOpen,
                      icon: Icon(
                        Icons.play_circle_outline_rounded,
                        size: 20,
                        color: scheme.primary,
                      ),
                      label: Text(
                        cta,
                        style: AppTextStyles.label().copyWith(
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _VideoThumb extends StatelessWidget {
  const _VideoThumb({
    required this.imageUrl,
    required this.loading,
    required this.aspectRatio,
    required this.isYoutube,
    required this.duration,
    required this.overlayTitle,
    required this.playSize,
    required this.radius,
  });

  final String? imageUrl;
  final bool loading;
  final double aspectRatio;
  final bool isYoutube;
  final String duration;
  final String? overlayTitle;
  final double playSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    const scrim = AppColors.gray900;
    final hasTitle = overlayTitle != null;

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final dpr = MediaQuery.devicePixelRatioOf(context);
            final memW = (constraints.maxWidth * dpr).round().clamp(120, 1280);
            return Stack(
              fit: StackFit.expand,
              children: [
                if (imageUrl != null)
                  CachedNetworkImage(
                    cacheManager: youtubeThumbCacheManager,
                    imageUrl: imageUrl!,
                    fit: BoxFit.cover,
                    memCacheWidth: memW,
                    fadeInDuration: const Duration(milliseconds: 260),
                    fadeOutDuration: Duration.zero,
                    placeholder: (_, _) => const _Shimmer(),
                    errorWidget: (_, _, _) => const _ThumbFallback(),
                  )
                else if (loading)
                  const _Shimmer()
                else
                  const _ThumbFallback(),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: hasTitle ? const [0, 0.45, 1] : const [0, 0.6, 1],
                      colors: [
                        scrim.withValues(alpha: 0.15),
                        scrim.withValues(alpha: 0.05),
                        scrim.withValues(alpha: hasTitle ? 0.78 : 0.35),
                      ],
                    ),
                  ),
                ),
                Center(child: _PlayButton(size: playSize)),
                Positioned(
                  left: AppSpacing.sm,
                  top: AppSpacing.sm,
                  child: _Chip(
                    icon: isYoutube
                        ? Icons.smart_display_rounded
                        : Icons.play_circle_rounded,
                    label: isYoutube ? 'YouTube' : 'Video',
                  ),
                ),
                if (duration.isNotEmpty)
                  Positioned(
                    right: AppSpacing.sm,
                    bottom: AppSpacing.sm,
                    child: _Chip(label: duration),
                  ),
                if (hasTitle)
                  Positioned(
                    left: AppSpacing.md,
                    right: duration.isNotEmpty ? 64 : AppSpacing.md,
                    bottom: AppSpacing.md,
                    child: Text(
                      overlayTitle!,
                      style: AppTextStyles.h3().copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                        shadows: [
                          Shadow(
                            color: scrim.withValues(alpha: 0.5),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.22),
            border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
          ),
          child: Icon(
            Icons.play_arrow_rounded,
            color: Colors.white,
            size: size * 0.6,
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.gray900.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 11, color: Colors.white),
              const SizedBox(width: 3),
            ],
            Text(
              label,
              style: AppTextStyles.caption().copyWith(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CtaButton extends StatelessWidget {
  const _CtaButton({
    required this.label,
    required this.onPressed,
    this.expand = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final button = FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
      icon: const Icon(Icons.play_circle_fill_rounded, size: 20),
      label: Text(
        label,
        style: AppTextStyles.label().copyWith(fontWeight: FontWeight.w700),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

class _DismissButton extends StatelessWidget {
  const _DismissButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: context.l10n.commonDismiss,
      child: Material(
        color: AppColors.gray900.withValues(alpha: 0.45),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: const SizedBox(
            width: 28,
            height: 28,
            child: Icon(Icons.close_rounded, size: 16, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class _Entrance extends StatelessWidget {
  const _Entrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 12),
          child: child,
        ),
      ),
    );
  }
}

class _Shimmer extends HookWidget {
  const _Shimmer();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = useAnimationController(
      duration: const Duration(milliseconds: 1300),
    );
    useEffect(() {
      controller.repeat();
      return null;
    }, const []);
    final base = isDark ? AppColors.surfaceTertiaryDark : AppColors.gray100;
    final highlight = Color.lerp(base, Colors.white, isDark ? 0.08 : 0.6)!;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final x = -2 + controller.value * 4;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(x - 1, -0.3),
              end: Alignment(x + 1, 0.3),
              colors: [base, highlight, base],
            ),
          ),
        );
      },
    );
  }
}

class _ThumbFallback extends StatelessWidget {
  const _ThumbFallback();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final a = scheme.primary.withValues(alpha: isDark ? 0.22 : 0.14);
    final b = scheme.tertiary.withValues(alpha: isDark ? 0.12 : 0.10);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(scheme.surfaceContainerHighest, a, 0.85)!,
            Color.lerp(scheme.surfaceContainerHighest, b, 0.9)!,
          ],
        ),
      ),
    );
  }
}

/// Landing spot for [ExplainerHomeFlight]: hidden while the poster is in the
/// air, then a soft bounce + glow ring once it lands.
class _FlightTarget extends StatefulWidget {
  const _FlightTarget({required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  State<_FlightTarget> createState() => _FlightTargetState();
}

class _FlightTargetState extends State<_FlightTarget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    ExplainerHomeFlight.phase.addListener(_onPhase);
  }

  void _onPhase() {
    if (!mounted) return;
    setState(() {});
    if (ExplainerHomeFlight.phase.value != ExplainerFlightPhase.landed) return;
    unawaited(
      _pulse.forward(from: 0).whenComplete(() {
        ExplainerHomeFlight.phase.value = ExplainerFlightPhase.idle;
      }),
    );
  }

  @override
  void dispose() {
    ExplainerHomeFlight.phase.removeListener(_onPhase);
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final flying =
        ExplainerHomeFlight.phase.value == ExplainerFlightPhase.flying;
    return AnimatedBuilder(
      animation: _pulse,
      child: KeyedSubtree(
        key: ExplainerHomeFlight.targetKey,
        child: Opacity(opacity: flying ? 0 : 1, child: widget.child),
      ),
      builder: (context, child) {
        final t = _pulse.value;
        final bounce = math.sin(t * math.pi) * (1 - t);
        final ring = Curves.easeOut.transform(t);
        return Transform.scale(
          scale: 1 + 0.05 * bounce,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              boxShadow: t == 0
                  ? null
                  : [
                      BoxShadow(
                        color: AppColors.primary.withValues(
                          alpha: 0.55 * (1 - ring),
                        ),
                        blurRadius: 6 + 18 * ring,
                        spreadRadius: 2 + 6 * ring,
                      ),
                    ],
            ),
            child: child,
          ),
        );
      },
    );
  }
}
