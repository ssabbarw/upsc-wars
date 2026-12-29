import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/layout/system_insets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/dismissible_modal_sheet.dart';
import '../data/daily_ca_share.dart';
import '../domain/daily_ca_schedule.dart';
import '../domain/daily_ca_source_links.dart';
import '../providers/daily_ca_providers.dart';
import 'daily_ca_source_link_row.dart';
import '../../../l10n/l10n.dart';

/// Date hub before starting a Daily CA paper: news date, source briefs, start.
Future<void> showDailyCaDaySheet({
  required BuildContext context,
  required String isoDate,
  required bool completed,
  required VoidCallback onStartTest,
  bool questionsReady = true,
  VoidCallback? onViewRankings,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DismissOnScrimTap(
      child: _DailyCaDaySheet(
        isoDate: isoDate,
        completed: completed,
        questionsReady: questionsReady,
        onStartTest: onStartTest,
        onViewRankings: onViewRankings,
      ),
    ),
  );
}

class _DailyCaDaySheet extends ConsumerWidget {
  const _DailyCaDaySheet({
    required this.isoDate,
    required this.completed,
    required this.questionsReady,
    required this.onStartTest,
    this.onViewRankings,
  });

  final String isoDate;
  final bool completed;
  final bool questionsReady;
  final VoidCallback onStartTest;
  final VoidCallback? onViewRankings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppColors.infoTextDark : AppColors.infoText;
    final softBg = isDark ? AppColors.infoBgDark : AppColors.infoBg;
    final weekly = DailyCaSchedule.isWeeklyPaperId(isoDate);
    final date = weekly
        ? (DailyCaSchedule.mondayFromWeeklyPaperId(isoDate) ??
              DailyCaSchedule.nowIst())
        : DailyCaSchedule.parseIsoDate(isoDate);
    final newsLabel = DateFormat('d MMM').format(date);
    final now = DailyCaSchedule.nowIst();
    final openPaperId = DailyCaSchedule.paperQuizPaperId(referenceIst: now);
    final isOpenPaper = openPaperId == isoDate;
    final isTodaysPaper = weekly
        ? isOpenPaper
        : DailyCaSchedule.isTodaysPaper(date, referenceIst: now);
    final titleDate = isOpenPaper
        ? DailyCaSchedule.quizMorningDate(date)
        : date;
    final dateLabel = DateFormat('d MMMM yyyy').format(titleDate);
    final board = isOpenPaper && !weekly
        ? ref.watch(dailyCaLeaderboardProvider(isoDate)).asData?.value
        : null;
    final attemptCount = board == null
        ? 0
        : (board.participantCount > 0
              ? board.participantCount
              : board.top.length);
    final isRevisionTest =
        weekly ||
        (ref.watch(dailyCaDayIsFallbackProvider(isoDate)).asData?.value ??
            false);
    final links = isRevisionTest
        ? const <DailyCaSourceLink>[]
        : DailyCaSourceLinks.forDate(date);
    final reviseHeading = isRevisionTest
        ? context.l10n.dcaRevisionLast7Days
        : isTodaysPaper
        ? context.l10n.dcaReviseYesterdayRec
        : context.l10n.dcaReviseThisDayRec;
    final ctaLabel = !questionsReady
        ? context.l10n.dcaAvailableSoon
        : completed
        ? context.l10n.dcaReviseThisTest
        : isOpenPaper
        ? context.l10n.dcaStartTodays
        : context.l10n.dcaStartTheTest;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sm,
        0,
        AppSpacing.sm,
        sheetBottomPadding(context, base: AppSpacing.sm),
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.86,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: AppSpacing.md),
                      decoration: BoxDecoration(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Text(
                    isOpenPaper
                        ? 'TODAY\'S PAPER'
                        : 'DAILY CURRENT AFFAIRS TEST',
                    style: AppTextStyles.caption().copyWith(
                      color: accent,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    dateLabel,
                    style: AppTextStyles.h1().copyWith(
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (isOpenPaper) ...[
                    Text(
                      context.l10n.dcaTestBasedOnNews(newsLabel, attemptCount),
                      style: AppTextStyles.bodySm().copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                        height: 1.45,
                      ),
                    ),
                    if (!completed) ...[
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.dcaLiveFeatureRanks,
                        style: AppTextStyles.bodySm().copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w700,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ] else ...[
                    Text(
                      context.l10n.dcaTestFromDate(newsLabel),
                      style: AppTextStyles.bodySm().copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                        height: 1.45,
                      ),
                    ),
                    if (onViewRankings != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.dcaRanksFromDate(newsLabel),
                        style: AppTextStyles.bodySm().copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w700,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: softBg,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: accent.withValues(alpha: 0.22)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          reviseHeading,
                          style: AppTextStyles.label().copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                            height: 1.35,
                          ),
                        ),
                        if (!isRevisionTest) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            context.l10n.dcaFavSources,
                            style: AppTextStyles.caption().copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          for (var i = 0; i < links.length; i++) ...[
                            if (i > 0) const SizedBox(height: 4),
                            DailyCaSourceLinkRow(link: links[i]),
                          ],
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: !questionsReady
                          ? null
                          : () {
                              Navigator.pop(context);
                              onStartTest();
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.onPrimary,
                        disabledBackgroundColor: AppColors.primary.withValues(
                          alpha: 0.45,
                        ),
                        disabledForegroundColor: AppColors.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                        ),
                      ),
                      child: Text(
                        ctaLabel,
                        style: AppTextStyles.label().copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.onPrimary,
                        ),
                      ),
                    ),
                  ),
                  if (onViewRankings != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          onViewRankings!();
                        },
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                          ),
                        ),
                        child: Text(
                          'Paper ranks',
                          style: AppTextStyles.label().copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (questionsReady) ...[
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height: 44,
                      child: TextButton.icon(
                        onPressed: () =>
                            unawaited(shareDailyCaPaper(isoDate: isoDate)),
                        icon: const Icon(Icons.ios_share_rounded, size: 18),
                        label: Text(
                          'Share link',
                          style: AppTextStyles.label().copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
