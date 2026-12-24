import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/providers/app_language_helpers.dart';
import '../../../core/providers/home_page_video_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/utils/youtube_thumb_cache.dart';
import '../../../shared/widgets/explainer_video_player_screen.dart';
import '../providers/home_activation_journey_provider.dart';
import '../widgets/get_started_card.dart';

/// Opens the dedicated "UPSC Wars Explained" screen listing all explainer videos.
Future<void> openExplainedVideosScreen(BuildContext context) async {
  await Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(builder: (_) => const ExplainedVideosScreen()),
  );
}

class ExplainedVideosScreen extends ConsumerWidget {
  const ExplainedVideosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final isHindi = watchAppLanguage(ref) == 'hi';
    final payloadAsync = ref.watch(homePageVideoPayloadProvider);
    final watchedIds = ref.watch(watchedExplainerVideosProvider);
    final journey = ref.watch(homeActivationJourneyProvider).asData?.value;
    final hasDoneAnyTest =
        (journey?.demoOrFirstTestDone ?? false) ||
        (journey?.scoredAttempts ?? 0) > 0;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.homeRightNowTitle)),
      body: SafeArea(
        child: payloadAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const SizedBox.shrink(),
          data: (payload) {
            final videos = payload?.videos ?? const <ExplainerVideoItem>[];
            if (videos.isEmpty) {
              return Center(
                child: Text(
                  'No videos available right now.',
                  style: AppTextStyles.bodySm().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              );
            }
            final watchedCount = videos
                .where((v) => watchedIds.contains(v.id))
                .length;

            return ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                Text(
                  '$watchedCount of ${videos.length} watched',
                  style: AppTextStyles.caption().copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                for (var i = 0; i < videos.length; i++) ...[
                  _ExplainerVideoTile(
                    video: videos[i],
                    index: i,
                    isHindi: isHindi,
                    watched: watchedIds.contains(videos[i].id),
                    borderColor: borderColor,
                    onTap: () =>
                        unawaited(openExplainerVideo(context, ref, videos[i])),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (!hasDoneAnyTest) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          context.l10n.activationTakeDemo,
                          style: AppTextStyles.h3().copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          context.l10n.activationDemoPitch,
                          style: AppTextStyles.bodySm().copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          height: 46,
                          child: FilledButton(
                            onPressed: () {
                              Navigator.of(context).pop();
                              unawaited(openGetStartedFromHome(context, ref));
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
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
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ExplainerVideoTile extends ConsumerWidget {
  const _ExplainerVideoTile({
    required this.video,
    required this.index,
    required this.isHindi,
    required this.watched,
    required this.borderColor,
    required this.onTap,
  });

  final ExplainerVideoItem video;
  final int index;
  final bool isHindi;
  final bool watched;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final thumbAsync = video.posterUrl == null && video.videoUrl.isNotEmpty
        ? ref.watch(youtubeThumbMetaProvider(video.videoUrl))
        : const AsyncData<YoutubeThumbMeta?>(null);
    final imageUrl = video.posterUrl ?? thumbAsync.asData?.value?.imageUrl;
    final title = video.effectiveTitle(isHindi: isHindi);
    final message = video.effectiveMessage(isHindi: isHindi);

    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: SizedBox(
                  width: 96,
                  height: 72,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (imageUrl != null && imageUrl.isNotEmpty)
                        CachedNetworkImage(
                          cacheManager: youtubeThumbCacheManager,
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                        )
                      else
                        ColoredBox(
                          color: scheme.primary.withValues(alpha: 0.14),
                        ),
                      ColoredBox(color: Colors.black.withValues(alpha: 0.25)),
                      const Center(
                        child: Icon(
                          Icons.play_circle_fill_rounded,
                          color: Colors.white,
                          size: 32,
                        ),
                      ),
                      if (video.duration.isNotEmpty)
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              video.duration,
                              style: AppTextStyles.caption().copyWith(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title.isNotEmpty ? title : 'Guide ${index + 1}',
                            style: AppTextStyles.label().copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (watched)
                          const Padding(
                            padding: EdgeInsets.only(left: AppSpacing.xs),
                            child: Icon(
                              Icons.check_circle_rounded,
                              size: 18,
                              color: AppColors.primary,
                            ),
                          ),
                      ],
                    ),
                    if (message.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        message,
                        style: AppTextStyles.caption().copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
