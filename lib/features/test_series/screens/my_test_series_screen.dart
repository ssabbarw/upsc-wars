import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/providers/catalog_providers.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../providers/test_series_providers.dart';
import '../../../l10n/l10n.dart';

/// Every test series the user bought (or tried), across years. A bought series
/// stays here after its Prelims is over: all tests remain attemptable and past
/// attempts keep their scores.
class MyTestSeriesScreen extends ConsumerWidget {
  const MyTestSeriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final idsAsync = ref.watch(mySeriesIdsProvider);
    final size = MediaQuery.sizeOf(context);
    final landscape =
        AppBreakpoints.isLandscapeTablet(size) &&
        size.width >= AppBreakpoints.largeTablet;
    final portraitTablet = AppBreakpoints.isPortraitTablet(size);

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Text('My Test Series'),
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: AppColors.transparent,
      ),
      body: idsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(context.l10n.tsLoadMineFail)),
        data: (ids) {
          if (ids.isEmpty) {
            return _EmptyMine(portraitTablet: portraitTablet);
          }
          if (landscape) {
            return _LandscapeMine(ids: ids);
          }
          return _StackedMine(ids: ids, portraitTablet: portraitTablet);
        },
      ),
    );
  }
}

class _EmptyMine extends StatelessWidget {
  const _EmptyMine({required this.portraitTablet});

  final bool portraitTablet;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(
          portraitTablet ? AppSpacing.xxl : AppSpacing.xl,
        ),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
              width: 0.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: isDark ? AppColors.warningBgDark : AppColors.warningBg,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: const Icon(
                  Icons.workspace_premium_outlined,
                  color: AppColors.warning,
                  size: 28,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                context.l10n.tsNoneStarted,
                textAlign: TextAlign.center,
                style: AppTextStyles.body().copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StackedMine extends StatelessWidget {
  const _StackedMine({required this.ids, required this.portraitTablet});

  final List<String> ids;
  final bool portraitTablet;

  @override
  Widget build(BuildContext context) {
    final hPad = portraitTablet ? AppSpacing.xxl : AppSpacing.lg;
    final maxWidth = portraitTablet
        ? AppBreakpoints.readingMaxWidth
        : double.infinity;
    final columns = portraitTablet ? 2 : 1;

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              hPad,
              AppSpacing.sm,
              hPad,
              AppSpacing.xxxl,
            ),
            children: [
              _MineIntro(count: ids.length),
              const SizedBox(height: AppSpacing.lg),
              ..._seriesRows(ids: ids, columns: columns),
            ],
          ),
        ),
      ),
    );
  }
}

class _LandscapeMine extends StatelessWidget {
  const _LandscapeMine({required this.ids});

  final List<String> ids;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final railWidth = size.width >= 1100 ? 340.0 : 300.0;
    final railFill = Color.lerp(
      scheme.surfaceContainerLowest,
      AppColors.warning,
      isDark ? 0.12 : 0.06,
    )!;
    final columns = size.width - railWidth >= 860 ? 2 : 1;

    return SafeArea(
      top: false,
      child: Row(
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
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                children: [_MineIntro(count: ids.length, embedded: true)],
              ),
            ),
          ),
          VerticalDivider(
            width: 1,
            thickness: 0.5,
            color: isDark ? AppColors.borderDark : AppColors.borderLight,
          ),
          Expanded(
            child: ListView(
              primary: false,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.xxl,
              ),
              children: _seriesRows(ids: ids, columns: columns),
            ),
          ),
        ],
      ),
    );
  }
}

class _MineIntro extends StatelessWidget {
  const _MineIntro({required this.count, this.embedded = false});

  final int count;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: embedded ? AppColors.transparent : scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: embedded
            ? null
            : Border.all(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
                width: 0.5,
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'My Test Series',
            style: AppTextStyles.h2().copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            context.l10n.settingsSeriesUnlocked(count),
            style: AppTextStyles.label().copyWith(color: AppColors.warning),
          ),
        ],
      ),
    );
  }
}

List<Widget> _seriesRows({required List<String> ids, required int columns}) {
  if (columns <= 1) {
    return [
      for (var i = 0; i < ids.length; i++) ...[
        _SeriesCard(seriesId: ids[i]),
        if (i < ids.length - 1) const SizedBox(height: AppSpacing.sm),
      ],
    ];
  }

  final rows = <Widget>[];
  for (var i = 0; i < ids.length; i += columns) {
    rows.add(
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var c = 0; c < columns; c++) ...[
            if (c > 0) const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: i + c < ids.length
                  ? _SeriesCard(seriesId: ids[i + c])
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
    if (i + columns < ids.length) {
      rows.add(const SizedBox(height: AppSpacing.sm));
    }
  }
  return rows;
}

class _SeriesCard extends ConsumerWidget {
  const _SeriesCard({required this.seriesId});

  final String seriesId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isHindi = ref.watch(appLanguageProvider).asData?.value == 'hi';
    final bundleAsync = ref.watch(seriesBundleProvider(seriesId));
    final statsAsync = ref.watch(seriesStatsProvider(seriesId));
    final owned =
        ref.watch(ownedSeriesIdsProvider).asData?.value.contains(seriesId) ??
        false;

    final bundle = bundleAsync.asData?.value;
    final stats = statsAsync.asData?.value;
    final title = bundle?.info.displayTitle(hindi: isHindi) ?? seriesId;

    final prelims = bundle?.info.prelimsDate;
    final over = prelims != null && prelims.isBefore(DateTime.now());

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: () => context.push('/test-series/$seriesId'),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
              width: 0.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.warningBgDark
                          : AppColors.warningBg,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: const Icon(
                      Icons.workspace_premium_rounded,
                      color: AppColors.warning,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      title,
                      style: AppTextStyles.h3().copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: owned
                          ? (isDark
                                ? AppColors.correctBgDark
                                : AppColors.primaryLight)
                          : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      owned
                          ? context.l10n.tsUnlocked
                          : context.l10n.tsFreeTests,
                      style: AppTextStyles.labelSm().copyWith(
                        color: owned
                            ? (isDark
                                  ? AppColors.correctTextDark
                                  : AppColors.primaryDeep)
                            : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (stats != null)
                Text(
                  '${context.l10n.tsAttemptedOf(stats.overall.attempted, stats.overall.total)}'
                  '${stats.hasAnyAttempt ? ' · ${context.l10n.tsAccuracyPct((stats.overallAccuracy * 100).round())}' : ''}',
                  style: AppTextStyles.bodyMd().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              else
                Text(
                  context.l10n.commonLoading,
                  style: AppTextStyles.bodyMd().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              if (over) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  context.l10n.tsPrelimsOver,
                  style: AppTextStyles.bodySm().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (bundle == null && bundleAsync.hasError) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  context.l10n.tsLoadSeriesFail,
                  style: AppTextStyles.bodySm().copyWith(
                    color: AppColors.wrong,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
