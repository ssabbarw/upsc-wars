import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../domain/memory_pair_models.dart';
import '../domain/memory_pair_scoring.dart';
import '../providers/memory_pairs_providers.dart';
import 'memory_pair_shared_widgets.dart';
import 'memory_pairs_layout.dart';
import '../../../l10n/l10n.dart';

class MemoryPairSetDetailView extends ConsumerWidget {
  const MemoryPairSetDetailView({
    super.key,
    required this.set,
    required this.lang,
    required this.onRevise,
    required this.onPlay,
  });

  final MemoryPairSetDefinition set;
  final String lang;
  final VoidCallback onRevise;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final difficulty = set.difficulty;
    final playCount = difficulty.pairCount.clamp(0, set.pairs.length);
    final statsAsync = ref.watch(
      memoryPairSetStatsProvider((set.id, difficulty)),
    );
    final bestSeconds = statsAsync.maybeWhen(
      data: (s) => s?.bestSeconds,
      orElse: () => null,
    );
    final lastPlayed = statsAsync.maybeWhen(
      data: (s) => s?.lastPlayedAt,
      orElse: () => null,
    );
    final landscape = memoryPairsLandscapeTablet(MediaQuery.sizeOf(context));

    final identity = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MemoryPairSubjectIcon(icon: set.icon, color: set.accentColor, size: 52),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                set.nameForLang(lang),
                style: AppTextStyles.h3().copyWith(color: scheme.onSurface),
              ),
              const SizedBox(height: 4),
              Text(
                set.subjectLabelForLang(lang),
                style: AppTextStyles.bodySm().copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              MemoryPairDifficultyChip(difficulty: difficulty),
            ],
          ),
        ),
      ],
    );

    final stats = MemoryPairSurfaceCard(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          children: [
            _StatCell(value: '$playCount', label: context.l10n.mpPairsInRound),
            _StatCell(
              value: bestSeconds != null
                  ? formatMemoryPairTime(bestSeconds)
                  : '—',
              label: context.l10n.mpBestTime,
              accent: true,
            ),
            _StatCell(
              value: memoryPairRelativePlayed(lastPlayed),
              label: context.l10n.mpLastPlayed,
              small: true,
            ),
          ],
        ),
      ),
    );

    final actions = Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onRevise,
            icon: const Icon(Icons.style_outlined, size: 18),
            label: Text(context.l10n.mpRevise),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          flex: 2,
          child: FilledButton.icon(
            onPressed: onPlay,
            icon: const Icon(Icons.play_arrow_rounded, size: 20),
            label: Text(context.l10n.mpPlayNow),
          ),
        ),
      ],
    );

    if (landscape) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final railWidth = memoryPairsRailWidth(MediaQuery.sizeOf(context).width);
      final railFill = Color.lerp(
        scheme.surfaceContainerLowest,
        set.accentColor,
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
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: MemoryPairSubjectIcon(
                        icon: set.icon,
                        color: set.accentColor,
                        size: 72,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      set.nameForLang(lang),
                      style: AppTextStyles.h2().copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      set.subjectLabelForLang(lang),
                      style: AppTextStyles.bodySm().copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: MemoryPairDifficultyChip(difficulty: difficulty),
                    ),
                    const Spacer(),
                    stats,
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView.separated(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.lg,
                      AppSpacing.xl,
                      AppSpacing.md,
                    ),
                    itemCount: playCount,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, i) {
                      final pair = set.pairs[i];
                      return MemoryPairSurfaceCard(
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                pair.termForLang(lang),
                                style: AppTextStyles.labelSm().copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward,
                              size: 16,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                pair.answerForLang(lang),
                                textAlign: TextAlign.right,
                                style: AppTextStyles.labelSm().copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.sm,
                    AppSpacing.xl,
                    AppSpacing.xl,
                  ),
                  child: actions,
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xxxl,
      ),
      children: [
        identity,
        const SizedBox(height: AppSpacing.lg),
        stats,
        const SizedBox(height: AppSpacing.xxxl),
        actions,
      ],
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.value,
    required this.label,
    this.accent = false,
    this.small = false,
  });

  final String value;
  final String label;
  final bool accent;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.md,
          horizontal: AppSpacing.sm,
        ),
        child: Column(
          children: [
            Text(
              value,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: (small ? AppTextStyles.labelSm() : AppTextStyles.h3())
                  .copyWith(
                    color: accent ? AppColors.primary : scheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption().copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
