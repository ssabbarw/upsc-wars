import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/providers/app_language_helpers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/en_hi_language_toggle.dart';
import '../../../shared/widgets/natural_height_card_grid.dart';
import '../domain/memory_pair_catalog_grouping.dart';
import '../domain/memory_pair_models.dart';
import '../domain/memory_pair_subject_meta.dart';
import '../providers/memory_pairs_providers.dart';
import 'memory_pairs_catalog_widgets.dart';
import 'memory_pairs_help_sheet.dart';
import 'memory_pairs_layout.dart';
import '../../../l10n/l10n.dart';

class MemoryPairsSetsView extends ConsumerWidget {
  const MemoryPairsSetsView({super.key, required this.onOpenSubject});

  final ValueChanged<MemoryPairSubjectGroup> onOpenSubject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = watchAppLanguage(ref);
    final async = ref.watch(memoryPairSetListProvider);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => Center(
        child: OutlinedButton(
          onPressed: () => ref.invalidate(memoryPairSetListProvider),
          child: Text(context.l10n.commonRetry),
        ),
      ),
      data: (items) {
        final groups = groupMemoryPairSetsBySubject(items, lang: lang);
        final landscape = memoryPairsLandscapeTablet(
          MediaQuery.sizeOf(context),
        );

        if (landscape) {
          return _LandscapeCatalog(
            lang: lang,
            groups: groups,
            onOpenSubject: onOpenSubject,
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.xxxl,
          ),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Memory Pairs',
                        style: AppTextStyles.h2().copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.l10n.mpTagline,
                        style: AppTextStyles.bodySm().copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                EnHiLanguageToggle(
                  language: lang,
                  onChanged: (v) =>
                      unawaited(switchAppLanguage(context, ref, v)),
                  minHeight: 32,
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () => showMemoryPairsHelpSheet(context),
                  icon: Icon(
                    Icons.help_outline_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: isDark
                        ? scheme.surfaceContainerHighest.withValues(alpha: 0.4)
                        : scheme.surfaceContainerLowest,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              context.l10n.mpBrowse,
              style: AppTextStyles.labelSm().copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            for (var i = 0; i < groups.length; i++)
              Padding(
                padding: EdgeInsets.only(
                  bottom: i < groups.length - 1 ? AppSpacing.sm : 0,
                ),
                child: _SubjectCard(
                  group: groups[i],
                  onTap: () => onOpenSubject(groups[i]),
                ),
              ),
            const SizedBox(height: AppSpacing.lg),
            _HowItWorksCard(onTap: () => showMemoryPairsHelpSheet(context)),
          ],
        );
      },
    );
  }
}

class _LandscapeCatalog extends ConsumerWidget {
  const _LandscapeCatalog({
    required this.lang,
    required this.groups,
    required this.onOpenSubject,
  });

  final String lang;
  final List<MemoryPairSubjectGroup> groups;
  final ValueChanged<MemoryPairSubjectGroup> onOpenSubject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final railWidth = memoryPairsRailWidth(MediaQuery.sizeOf(context).width);
    final railFill = Color.lerp(
      scheme.surfaceContainerLowest,
      AppColors.primary,
      isDark ? 0.10 : 0.05,
    )!;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: railWidth,
          child: ColoredBox(
            color: railFill,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Memory Pairs',
                    style: AppTextStyles.h2().copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.mpTagline,
                    style: AppTextStyles.bodySm().copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      EnHiLanguageToggle(
                        language: lang,
                        onChanged: (v) =>
                            unawaited(switchAppLanguage(context, ref, v)),
                        minHeight: 32,
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        onPressed: () => showMemoryPairsHelpSheet(context),
                        icon: Icon(
                          Icons.help_outline_rounded,
                          color: scheme.onSurfaceVariant,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: isDark
                              ? scheme.surfaceContainerHighest.withValues(
                                  alpha: 0.4,
                                )
                              : scheme.surfaceContainerLowest,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  _HowItWorksCard(
                    onTap: () => showMemoryPairsHelpSheet(context),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.md,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Text(
                  context.l10n.mpBrowse,
                  style: AppTextStyles.labelSm().copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: NaturalHeightCardGrid(
                  primary: false,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
                    AppSpacing.xxl,
                  ),
                  itemCount: groups.length,
                  itemBuilder: (context, i) => _SubjectCard(
                    group: groups[i],
                    compact: true,
                    onTap: () => onOpenSubject(groups[i]),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({
    required this.group,
    required this.onTap,
    this.compact = false,
  });

  final MemoryPairSubjectGroup group;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final visual = memoryPairSubjectVisual(group.subjectKey);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: memoryPairCatalogCardDecoration(context),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: visual.accent.withValues(
                              alpha:
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? 0.22
                                  : 0.14,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            visual.icon,
                            color: visual.accent,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                group.subjectLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.label().copyWith(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.l10n.mpTopics(group.totalSets),
                                style: AppTextStyles.caption().copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    MemoryPairDifficultyCountStrip(
                      easy: group.countForDifficulty(MemoryPairDifficulty.easy),
                      medium: group.countForDifficulty(
                        MemoryPairDifficulty.medium,
                      ),
                      hard: group.countForDifficulty(MemoryPairDifficulty.hard),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: visual.accent.withValues(
                          alpha: Theme.of(context).brightness == Brightness.dark
                              ? 0.22
                              : 0.14,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(visual.icon, color: visual.accent, size: 24),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.subjectLabel,
                            style: AppTextStyles.label().copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            context.l10n.mpTopics(group.totalSets),
                            style: AppTextStyles.caption().copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    MemoryPairDifficultyCountStrip(
                      easy: group.countForDifficulty(MemoryPairDifficulty.easy),
                      medium: group.countForDifficulty(
                        MemoryPairDifficulty.medium,
                      ),
                      hard: group.countForDifficulty(MemoryPairDifficulty.hard),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _HowItWorksCard extends StatelessWidget {
  const _HowItWorksCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.08),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.emoji_events_outlined,
                  color: AppColors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.mpHowItWorksQ,
                      style: AppTextStyles.label().copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.l10n.mpGroupedNote,
                      style: AppTextStyles.caption().copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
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
