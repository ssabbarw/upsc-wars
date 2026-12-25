import 'package:flutter/material.dart';

import '../../../core/constants/subject_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/natural_height_card_grid.dart';
import '../domain/memory_pair_catalog_grouping.dart';
import '../domain/memory_pair_models.dart';
import '../domain/memory_pair_scoring.dart';
import '../domain/memory_pair_subject_meta.dart';
import 'memory_pair_shared_widgets.dart';
import 'memory_pairs_catalog_widgets.dart';
import 'memory_pairs_layout.dart';
import '../../../l10n/l10n.dart';

class MemoryPairsSubjectView extends StatelessWidget {
  const MemoryPairsSubjectView({
    super.key,
    required this.group,
    required this.lang,
    required this.onOpenSet,
  });

  final MemoryPairSubjectGroup group;
  final String lang;
  final ValueChanged<MemoryPairSetDefinition> onOpenSet;

  @override
  Widget build(BuildContext context) {
    final visual = memoryPairSubjectVisual(group.subjectKey);
    final items = group.sortedItems;
    final landscape = memoryPairsLandscapeTablet(MediaQuery.sizeOf(context));

    if (landscape) {
      return _LandscapeSubjectView(
        group: group,
        lang: lang,
        visual: visual,
        items: items,
        onOpenSet: onOpenSet,
      );
    }

    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xxxl,
      ),
      children: [
        Text(
          visual.subtitleForLang(lang),
          style: AppTextStyles.bodySm().copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i < items.length - 1 ? AppSpacing.sm : 0,
            ),
            child: _TopicCard(
              item: items[i],
              lang: lang,
              onTap: items[i].isUnlocked
                  ? () => onOpenSet(items[i].definition)
                  : null,
            ),
          ),
      ],
    );
  }
}

class _LandscapeSubjectView extends StatelessWidget {
  const _LandscapeSubjectView({
    required this.group,
    required this.lang,
    required this.visual,
    required this.items,
    required this.onOpenSet,
  });

  final MemoryPairSubjectGroup group;
  final String lang;
  final MemoryPairSubjectVisual visual;
  final List<MemoryPairSetListItem> items;
  final ValueChanged<MemoryPairSetDefinition> onOpenSet;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final railWidth = memoryPairsRailWidth(MediaQuery.sizeOf(context).width);
    final railFill = Color.lerp(
      scheme.surfaceContainerLowest,
      visual.accent,
      isDark ? 0.10 : 0.05,
    )!;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: railWidth,
          child: ColoredBox(
            color: railFill,
            child: ListView(
              primary: false,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: visual.accent.withValues(
                        alpha: isDark ? 0.22 : 0.14,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(visual.icon, color: visual.accent, size: 36),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  group.subjectLabel,
                  style: AppTextStyles.h2().copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  visual.subtitleForLang(lang),
                  style: AppTextStyles.bodySm().copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  context.l10n.mpTopics(group.totalSets),
                  style: AppTextStyles.labelSm().copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                MemoryPairDifficultyCountStrip(
                  easy: group.countForDifficulty(MemoryPairDifficulty.easy),
                  medium: group.countForDifficulty(MemoryPairDifficulty.medium),
                  hard: group.countForDifficulty(MemoryPairDifficulty.hard),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: NaturalHeightCardGrid(
            primary: false,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.xl,
              AppSpacing.xxl,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) => _TopicCard(
              item: items[i],
              lang: lang,
              onTap: items[i].isUnlocked
                  ? () => onOpenSet(items[i].definition)
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _TopicCard extends StatelessWidget {
  const _TopicCard({
    required this.item,
    required this.lang,
    required this.onTap,
  });

  final MemoryPairSetListItem item;
  final String lang;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final def = item.definition;
    final scheme = Theme.of(context).colorScheme;
    final unlocked = item.isUnlocked;
    final playCount = def.difficulty.pairCount.clamp(0, def.pairs.length);

    final tierStars = () {
      if (item.bestSeconds != null) {
        return starsForTime(item.bestSeconds!, playCount).clamp(1, 3);
      }
      return switch (def.difficulty) {
        MemoryPairDifficulty.easy => 1,
        MemoryPairDifficulty.medium => 2,
        MemoryPairDifficulty.hard => 3,
      };
    }();

    final pct = item.unlockRequired == 0
        ? 100
        : ((item.unlockProgress / item.unlockRequired) * 100).round().clamp(
            0,
            100,
          );
    final progress = item.unlockRequired == 0
        ? 1.0
        : (item.unlockProgress / item.unlockRequired).clamp(0.0, 1.0);
    final unlockSubjectLabel =
        SubjectConstants.bySlug(def.unlockSubjectSlug)?.displayName ??
        def.unlockSubjectSlug;

    return Opacity(
      opacity: unlocked ? 1 : 0.7,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Ink(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: memoryPairCatalogCardDecoration(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MemoryPairSubjectIcon(
                      icon: def.icon,
                      color: def.accentColor,
                      size: 44,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            def.nameForLang(lang),
                            style: AppTextStyles.label().copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (unlocked) ...[
                            const SizedBox(height: 4),
                            Text(
                              memoryPairSetBlurb(def, lang),
                              style: AppTextStyles.caption().copyWith(
                                color: scheme.onSurfaceVariant,
                                height: 1.35,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          MemoryPairDifficultyChip(difficulty: def.difficulty),
                        ],
                      ),
                    ),
                    Icon(
                      unlocked
                          ? Icons.chevron_right_rounded
                          : Icons.lock_outline,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                    ),
                  ],
                ),
                if (!unlocked) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    context.l10n.mpUnlock(
                      item.unlockRequired,
                      unlockSubjectLabel,
                    ),
                    style: AppTextStyles.bodySm().copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                            backgroundColor: scheme.surfaceContainerHighest,
                            color: AppColors.primary.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        '$pct%',
                        style: AppTextStyles.labelSm().copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.mpUnlockDone(
                      item.unlockProgress,
                      item.unlockRequired,
                    ),
                    style: AppTextStyles.caption().copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
                if (unlocked) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (item.bestSeconds != null) ...[
                        Text(
                          formatMemoryPairTime(item.bestSeconds!),
                          style: AppTextStyles.caption().copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      MemoryPairTierStars(filled: tierStars),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
