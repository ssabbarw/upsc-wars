import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/constants/pyq_constants.dart';
import '../../../core/presentation/session_subject_label.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/test_config_bottom_sheet.dart';
import '../providers/pyq_year_packs_provider.dart';
import '../../../l10n/l10n.dart';

class PyqYearPacksScreen extends ConsumerWidget {
  const PyqYearPacksScreen({super.key, required this.year});

  final String year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.borderDark : AppColors.borderLight;
    final async = ref.watch(pyqYearPacksDataProvider(year));
    final size = MediaQuery.sizeOf(context);
    final landscape =
        AppBreakpoints.isLandscapeTablet(size) &&
        size.width >= AppBreakpoints.largeTablet;

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        title: Text(
          displayNameForSessionSubject(PyqConstants.subjectSlugForYear(year)),
        ),
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: AppColors.transparent,
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.pyqLoadFailed,
                  style: AppTextStyles.h3().copyWith(color: scheme.onSurface),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '$e',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodySm().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                OutlinedButton(
                  onPressed: () =>
                      ref.invalidate(pyqYearPacksDataProvider(year)),
                  child: Text(
                    context.l10n.commonRetry,
                    style: AppTextStyles.label(),
                  ),
                ),
              ],
            ),
          ),
        ),
        data: (d) {
          if (d.packUuids.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Text(
                  context.l10n.pyqNoQuestionsYear(year),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            );
          }

          void openPack(int i) {
            final uuids = d.packUuids[i];
            unawaited(
              showTestConfigBottomSheet(
                context: context,
                args: TestConfigSheetArgs(
                  subject: d.subject,
                  topic: PyqConstants.packTopic(i),
                  subjectDisplayName: displayNameForSessionSubject(d.subject),
                  topicDisplayName: context.l10n.pyqSetOf(
                    i + 1,
                    d.packUuids.length,
                  ),
                  availableQuestionCount: uuids.length,
                  topicCountWhenSubjectOnly: 1,
                  lockedQuestionCount: uuids.length,
                  specificQuestionUuids: uuids,
                  fixedQuestionSetLabel: context.l10n.pyqFixedOrder(
                    uuids.length,
                  ),
                  analyticsFeatureKey: 'pyq_year_pack',
                  onSessionCreated: (sessionId) async {
                    await context.push('/test/$sessionId');
                    if (context.mounted) {
                      ref.invalidate(pyqYearPacksDataProvider(year));
                    }
                  },
                ),
              ),
            );
          }

          return SafeArea(
            top: false,
            child: landscape
                ? _PyqLandscapePacks(
                    year: year,
                    data: d,
                    border: border,
                    onOpen: openPack,
                  )
                : _PyqPackGrid(
                    data: d,
                    border: border,
                    onOpen: openPack,
                    fillRow: false,
                  ),
          );
        },
      ),
    );
  }
}

class _PyqLandscapePacks extends StatelessWidget {
  const _PyqLandscapePacks({
    required this.year,
    required this.data,
    required this.border,
    required this.onOpen,
  });

  final String year;
  final PyqYearPacksData data;
  final Color border;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final done = data.packCompleted.where((c) => c).length;
    final totalQs = data.packUuids.fold<int>(0, (n, p) => n + p.length);
    final firstOpen = data.packCompleted.indexWhere((c) => !c);
    final railWidth = MediaQuery.sizeOf(context).width >= 1100 ? 340.0 : 300.0;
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
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    year,
                    style: AppTextStyles.h1().copyWith(
                      color: scheme.onSurface,
                      fontSize: 64,
                      fontWeight: FontWeight.w800,
                      height: 1,
                      letterSpacing: -1.5,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    context.l10n.pyqQuestionsRange(1, totalQs),
                    style: AppTextStyles.body().copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    context.l10n.practiceTestsProgress(
                      done,
                      data.packUuids.length,
                    ),
                    style: AppTextStyles.label().copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        VerticalDivider(width: 1, thickness: 0.5, color: border),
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
                  context.l10n.practiceTabTests.toUpperCase(),
                  style: AppTextStyles.caption().copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Expanded(
                child: GridView.builder(
                  primary: false,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
                    AppSpacing.xxl,
                  ),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 280,
                    mainAxisExtent: 168,
                    crossAxisSpacing: AppSpacing.md,
                    mainAxisSpacing: AppSpacing.md,
                  ),
                  itemCount: data.packUuids.length,
                  itemBuilder: (context, i) {
                    final uuids = data.packUuids[i];
                    final startQ = i * PyqConstants.questionsPerPack + 1;
                    final endQ = startQ + uuids.length - 1;
                    final completed =
                        i < data.packCompleted.length && data.packCompleted[i];
                    return _PyqPackCard(
                      index: i,
                      startQ: startQ,
                      endQ: endQ,
                      completed: completed,
                      highlighted: i == firstOpen,
                      border: border,
                      onTap: () => onOpen(i),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PyqPackGrid extends StatelessWidget {
  const _PyqPackGrid({
    required this.data,
    required this.border,
    required this.onOpen,
    required this.fillRow,
  });

  final PyqYearPacksData data;
  final Color border;
  final ValueChanged<int> onOpen;

  /// Landscape tablets stretch a short pack row across the width.
  final bool fillRow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final done = data.packCompleted.where((c) => c).length;
    final totalQs = data.packUuids.fold<int>(0, (n, p) => n + p.length);
    final firstOpen = data.packCompleted.indexWhere((c) => !c);
    final hPad = MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet
        ? AppSpacing.xxl
        : AppSpacing.lg;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            hPad,
            AppSpacing.md,
            hPad,
            AppSpacing.lg,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.pyqQuestionsRange(1, totalQs),
                  style: AppTextStyles.body().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                context.l10n.practiceTestsProgress(done, data.packUuids.length),
                style: AppTextStyles.labelSm().copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final count = data.packUuids.length;
              final columns = fillRow && count <= 4
                  ? count
                  : constraints.maxWidth >= 900
                  ? 4
                  : constraints.maxWidth >= 600
                  ? 3
                  : 2;
              return GridView.builder(
                primary: false,
                padding: EdgeInsets.fromLTRB(hPad, 0, hPad, AppSpacing.xxl),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: 168,
                  crossAxisSpacing: AppSpacing.md,
                  mainAxisSpacing: AppSpacing.md,
                ),
                itemCount: count,
                itemBuilder: (context, i) {
                  final uuids = data.packUuids[i];
                  final startQ = i * PyqConstants.questionsPerPack + 1;
                  final endQ = startQ + uuids.length - 1;
                  final completed =
                      i < data.packCompleted.length && data.packCompleted[i];
                  return _PyqPackCard(
                    index: i,
                    startQ: startQ,
                    endQ: endQ,
                    completed: completed,
                    highlighted: i == firstOpen,
                    border: border,
                    onTap: () => onOpen(i),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PyqPackCard extends StatelessWidget {
  const _PyqPackCard({
    required this.index,
    required this.startQ,
    required this.endQ,
    required this.completed,
    required this.highlighted,
    required this.border,
    required this.onTap,
  });

  final int index;
  final int startQ;
  final int endQ;
  final bool completed;
  final bool highlighted;
  final Color border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = highlighted
        ? AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.10)
        : scheme.surface;
    final outline = highlighted
        ? AppColors.primary
        : completed
        ? AppColors.correct.withValues(alpha: isDark ? 0.45 : 0.35)
        : border;

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: outline, width: highlighted ? 1.2 : 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: completed
                          ? (isDark
                                ? AppColors.correctBgDark
                                : AppColors.correctBg)
                          : AppColors.primary.withValues(
                              alpha: isDark ? 0.22 : 0.12,
                            ),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: completed
                        ? Icon(
                            Icons.check_rounded,
                            color: isDark
                                ? AppColors.correctTextDark
                                : AppColors.correct,
                          )
                        : Text(
                            '${index + 1}',
                            style: AppTextStyles.label().copyWith(
                              color: isDark
                                  ? AppColors.correctTextDark
                                  : AppColors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                  const Spacer(),
                  Icon(
                    completed
                        ? Icons.replay_rounded
                        : Icons.chevron_right_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              const Spacer(),
              Text(
                context.l10n.pyqTestN(index + 1),
                style: AppTextStyles.label().copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                completed
                    ? context.l10n.commonCompleted
                    : context.l10n.pyqQuestionsRange(startQ, endQ),
                style: AppTextStyles.caption().copyWith(
                  color: completed
                      ? (isDark
                            ? AppColors.correctTextDark
                            : AppColors.correctText)
                      : scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
