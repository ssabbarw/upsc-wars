import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/layout/system_insets.dart';
import '../../../core/providers/user_database_provider.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/app_toast.dart';
import '../domain/daily_ca_schedule.dart';
import '../domain/daily_ca_scoring.dart';
import '../domain/daily_ca_source_links.dart';
import '../domain/open_daily_ca_test.dart';
import '../widgets/daily_ca_action_sheet.dart';
import '../daily_ca_admin_constants.dart';
import '../daily_ca_share_constants.dart';
import '../data/daily_ca_share.dart';
import '../providers/daily_ca_providers.dart';
import '../widgets/daily_ca_date_strip.dart';
import '../widgets/daily_ca_month_calendar.dart';
import '../widgets/daily_ca_source_link_row.dart';
import '../widgets/daily_ca_streak_card.dart';
import '../widgets/daily_ca_yesterday_leaderboard_hero.dart';
import '../../home/domain/daily_rituals.dart';
import '../../home/providers/auth_providers.dart';
import '../../../l10n/l10n.dart';

class DailyCaScreen extends HookConsumerWidget {
  const DailyCaScreen({
    super.key,
    this.autoStartPaper = false,
    this.focusDateId,
  });

  /// Set from the morning notification tap so it lands on the quiz itself.
  final bool autoStartPaper;

  /// From `https://upscwars.in/daily-ca/{date|today}` — opens that paper.
  final String? focusDateId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final minDate = ref
        .watch(dailyCaCalendarMinDateProvider)
        .maybeWhen(
          data: (date) => date,
          orElse: () => DailyCaSchedule.defaultCalendarMinDate,
        );
    final istNow = DailyCaSchedule.nowIst();
    final paperIso = DailyCaSchedule.expectedPaperId(referenceIst: istNow);
    final paperLiveAsync = ref.watch(dailyCaScheduledPaperIsLiveProvider);
    final paperLive = paperLiveAsync.asData?.value ?? false;
    final paperChecking = paperLiveAsync.isLoading;
    final days = DailyCaSchedule.selectableQuizMornings(
      minDate: minDate,
      referenceIst: istNow,
    );
    final selectedMorning = useState<DateTime?>(
      days.isEmpty ? null : days.last,
    );
    final visibleMonth = useState(DateTime(istNow.year, istNow.month));
    final attemptedAsync = ref.watch(dailyCaLocalAttemptedDatesProvider);
    final attempted = attemptedAsync.asData?.value ?? const <String>{};
    final launching = useState(false);
    final size = MediaQuery.sizeOf(context);
    final landscape = AppBreakpoints.isLandscapeTablet(size);
    final compact = !landscape && size.height < 760;

    useEffect(() {
      unawaited(markDailyRitualOpened(ref, DailyRitualIds.dailyCa));
      return null;
    }, const []);

    final paperCompleted = attempted.contains(paperIso);
    Future<void> openDayTest(String isoDate, {required bool isRevise}) async {
      if (launching.value) return;
      launching.value = true;
      try {
        await startDailyCaTest(
          context: context,
          ref: ref,
          isoDate: isoDate,
          isRevise: isRevise,
          source: 'daily_ca_hub',
          onFinished: () {
            ref.invalidate(dailyCaLocalAttemptedDatesProvider);
            ref.invalidate(dailyCaDayCompletedProvider(isoDate));
            ref.invalidate(dailyCaLatestAttemptProvider);
          },
        );
      } finally {
        launching.value = false;
      }
    }

    Future<void> openPaperReview(String isoDate) async {
      final db = ref.read(userDatabaseProvider);
      final sessionId = await db.sessionsDao.getLatestCompletedDailyCaSessionId(
        isoDate,
      );
      if (!context.mounted || sessionId == null) return;
      context.push('/history/$sessionId');
    }

    Future<void> openSubmittedPaper(String isoDate) async {
      await showDailyCaSubmittedSheet(
        context: context,
        onReview: () => unawaited(openPaperReview(isoDate)),
        onReattempt: () => unawaited(openDayTest(isoDate, isRevise: true)),
      );
    }

    Future<void> openPaperResults(String isoDate) async {
      final db = ref.read(userDatabaseProvider);
      final sessionId = await db.sessionsDao.getLatestCompletedDailyCaSessionId(
        isoDate,
      );
      if (!context.mounted || sessionId == null) return;
      final ranksOn =
          ref.read(dailyCaRanksRemoteEnabledProvider).asData?.value ?? false;
      context.push(
        ranksOn ? dailyCaResultsRoute(sessionId) : '/results/$sessionId',
      );
    }

    final openDayTestStable = useCallback(openDayTest, [paperCompleted]);

    final focusIso = () {
      final raw = focusDateId?.trim();
      if (raw == null || raw.isEmpty) return null;
      if (DailyCaShareConstants.isTodaySegment(raw)) return paperIso;
      if (DailyCaShareConstants.isValidDateId(raw)) return raw;
      return null;
    }();

    final autoStarted = useRef(false);
    useEffect(
      () {
        if (!autoStartPaper || autoStarted.value) return null;
        if (focusIso != null) {
          // Deep link / Universal Link: open the requested date once ready.
          if (paperChecking &&
              DailyCaShareConstants.isTodaySegment(focusDateId?.trim() ?? '')) {
            return null;
          }
          autoStarted.value = true;
          final target = focusIso;
          if (!attemptedAsync.hasValue) return null;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            unawaited(
              attempted.contains(target)
                  ? openSubmittedPaper(target)
                  : openDayTestStable(target, isRevise: false),
            );
          });
          return null;
        }
        if (paperChecking) return null;
        autoStarted.value = true;
        if (!paperLive) return null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(
            paperCompleted
                ? openSubmittedPaper(paperIso)
                : openDayTestStable(paperIso, isRevise: false),
          );
        });
        return null;
      },
      [
        autoStartPaper,
        paperIso,
        paperLive,
        paperChecking,
        focusIso,
        focusDateId,
        attemptedAsync.hasValue,
      ],
    );

    final morning = selectedMorning.value ?? (days.isEmpty ? null : days.last);
    final contentDate = morning == null
        ? null
        : DailyCaSchedule.calendarTapContentDate(morning, referenceIst: istNow);
    final contentIso = morning == null
        ? null
        : DailyCaSchedule.paperIdForQuizMorning(morning, referenceIst: istNow);
    final selectedIsToday =
        contentIso != null &&
        contentIso == DailyCaSchedule.paperQuizPaperId(referenceIst: istNow);
    final selectedAttempted =
        contentIso != null && attempted.contains(contentIso);
    final selectedOpen =
        contentIso != null &&
        (selectedIsToday
            ? paperLive
            : DailyCaSchedule.isWeeklyPaperId(contentIso)
            ? DailyCaSchedule.isWeeklyPaperPublished(
                DailyCaSchedule.mondayFromWeeklyPaperId(contentIso)!,
                referenceIst: istNow,
              )
            : contentDate != null &&
                  DailyCaSchedule.isPublishedForDate(
                    contentDate,
                    referenceIst: istNow,
                  ));

    final isRevisionTest =
        contentIso != null &&
        (DailyCaSchedule.isWeeklyPaperId(contentIso) ||
            (ref
                    .watch(dailyCaDayIsFallbackProvider(contentIso))
                    .asData
                    ?.value ??
                false));
    final questionCount = contentIso == null
        ? 0
        : ref
                  .watch(dailyCaLeaderboardProvider(contentIso))
                  .asData
                  ?.value
                  ?.questionCount ??
              0;
    final marks = DailyCaScoring.maxPoints(questionCount).round();
    final locale = Localizations.localeOf(context).toString();
    final dayLabel = morning == null ? null : _dayLabel(morning, locale);
    final attemptLabel = dayLabel == null
        ? context.l10n.dcaAttempt
        : !selectedOpen
        ? context.l10n.dcaDayOpensSoon(dayLabel)
        : selectedAttempted
        ? context.l10n.dcaReviseOrReattempt
        : context.l10n.dcaAttemptDay(dayLabel);

    void leave() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/');
      }
    }

    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        context.go('/');
      },
      child: Scaffold(
        backgroundColor: isDark
            ? AppColors.surfaceTertiaryDark
            : AppColors.surfaceTertiaryLight,
        appBar: AppBar(
          leading: IconButton(
            tooltip: context.l10n.commonBack,
            onPressed: leave,
            icon: const BackButtonIcon(),
          ),
          centerTitle: true,
          title: const Text('Daily Current Affairs'),
          actions: [
            IconButton(
              tooltip: 'Share',
              onPressed: () => unawaited(shareDailyCaPaper()),
              icon: const Icon(Icons.ios_share_rounded),
            ),
          ],
        ),
        body: landscape
            ? _LandscapeHub(
                minDate: minDate,
                today: istNow,
                paperIso: paperIso,
                attempted: attempted,
                selectedMorning: morning,
                visibleMonth: visibleMonth.value,
                onMonthChanged: (month) => visibleMonth.value = month,
                onSelected: (day) {
                  selectedMorning.value = day;
                  visibleMonth.value = DateTime(day.year, day.month);
                },
                contentIso: contentIso,
                contentDate: contentDate,
                selectedIsToday: selectedIsToday,
                selectedAttempted: selectedAttempted,
                isRevisionTest: isRevisionTest,
                attemptLabel: attemptLabel,
                questionCount: questionCount,
                marks: marks,
                launching: launching.value,
                paperChecking: paperChecking,
                selectedOpen: selectedOpen,
                onAttempt: contentIso == null
                    ? null
                    : () => unawaited(
                        selectedAttempted
                            ? openSubmittedPaper(contentIso)
                            : openDayTest(contentIso, isRevise: false),
                      ),
                onReview: contentIso == null || !selectedAttempted
                    ? null
                    : () => unawaited(openPaperResults(contentIso)),
              )
            : _PortraitHub(
                compact: compact,
                days: days,
                today: istNow,
                attempted: attempted,
                onSelected: (day) => selectedMorning.value = day,
                contentIso: contentIso,
                contentDate: contentDate,
                selectedIsToday: selectedIsToday,
                selectedAttempted: selectedAttempted,
                isRevisionTest: isRevisionTest,
                attemptLabel: attemptLabel,
                questionCount: questionCount,
                marks: marks,
                launching: launching.value,
                paperChecking: paperChecking,
                selectedOpen: selectedOpen,
                onAttempt: contentIso == null
                    ? null
                    : () => unawaited(
                        selectedAttempted
                            ? openSubmittedPaper(contentIso)
                            : openDayTest(contentIso, isRevise: false),
                      ),
                onReview: contentIso == null || !selectedAttempted
                    ? null
                    : () => unawaited(openPaperResults(contentIso)),
              ),
      ),
    );
  }
}

class _PortraitHub extends StatelessWidget {
  const _PortraitHub({
    required this.compact,
    required this.days,
    required this.today,
    required this.attempted,
    required this.onSelected,
    required this.contentIso,
    required this.contentDate,
    required this.selectedIsToday,
    required this.selectedAttempted,
    required this.isRevisionTest,
    required this.attemptLabel,
    required this.questionCount,
    required this.marks,
    required this.launching,
    required this.paperChecking,
    required this.selectedOpen,
    required this.onAttempt,
    required this.onReview,
  });

  final bool compact;
  final List<DateTime> days;
  final DateTime today;
  final Set<String> attempted;
  final ValueChanged<DateTime> onSelected;
  final String? contentIso;
  final DateTime? contentDate;
  final bool selectedIsToday;
  final bool selectedAttempted;
  final bool isRevisionTest;
  final String attemptLabel;
  final int questionCount;
  final int marks;
  final bool launching;
  final bool paperChecking;
  final bool selectedOpen;
  final VoidCallback? onAttempt;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final portraitTablet = AppBreakpoints.isPortraitTablet(
      MediaQuery.sizeOf(context),
    );
    final hPad = portraitTablet
        ? AppSpacing.xxl
        : (compact ? AppSpacing.md : AppSpacing.lg);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: portraitTablet
              ? AppBreakpoints.readingMaxWidth
              : double.infinity,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            hPad,
            compact ? AppSpacing.sm : AppSpacing.md,
            hPad,
            0,
          ),
          child: ListView(
            padding: EdgeInsets.only(
              bottom: paddedBottomInset(
                context,
                compact ? AppSpacing.sm : AppSpacing.md,
              ),
            ),
            children: [
              DailyCaDateStrip(
                days: days,
                today: today,
                attemptedContentDates: attempted,
                onSelected: onSelected,
              ),
              SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md),
              if (contentIso != null &&
                  !DailyCaSchedule.isWeeklyPaperId(contentIso!))
                DailyCaYesterdayLeaderboardHero(
                  contentIso: contentIso!,
                  compact: compact,
                ),
              const SizedBox(height: AppSpacing.sm),
              _AttemptButton(
                label: attemptLabel,
                questionCount: questionCount,
                marks: marks,
                onPressed:
                    launching ||
                        contentIso == null ||
                        (selectedIsToday && paperChecking) ||
                        !selectedOpen
                    ? null
                    : onAttempt,
              ),
              const SizedBox(height: AppSpacing.lg),
              const DailyCaStreakCard(),
              const SizedBox(height: AppSpacing.lg),
              _DayReading(
                contentDate: contentDate,
                isToday: selectedIsToday,
                attempted: selectedAttempted,
                isRevisionTest: isRevisionTest,
                onReview: onReview,
              ),
              const SizedBox(height: AppSpacing.md),
              const _LastTestLine(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Landscape tablet: month calendar on the left, paper widgets on the right.
/// The attempt button sits under the leaderboard so the selected day's
/// action stays with the paper, not the calendar.
class _LandscapeHub extends StatelessWidget {
  const _LandscapeHub({
    required this.minDate,
    required this.today,
    required this.paperIso,
    required this.attempted,
    required this.selectedMorning,
    required this.visibleMonth,
    required this.onMonthChanged,
    required this.onSelected,
    required this.contentIso,
    required this.contentDate,
    required this.selectedIsToday,
    required this.selectedAttempted,
    required this.isRevisionTest,
    required this.attemptLabel,
    required this.questionCount,
    required this.marks,
    required this.launching,
    required this.paperChecking,
    required this.selectedOpen,
    required this.onAttempt,
    required this.onReview,
  });

  final DateTime minDate;
  final DateTime today;
  final String paperIso;
  final Set<String> attempted;
  final DateTime? selectedMorning;
  final DateTime visibleMonth;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onSelected;
  final String? contentIso;
  final DateTime? contentDate;
  final bool selectedIsToday;
  final bool selectedAttempted;
  final bool isRevisionTest;
  final String attemptLabel;
  final int questionCount;
  final int marks;
  final bool launching;
  final bool paperChecking;
  final bool selectedOpen;
  final VoidCallback? onAttempt;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final bottom = paddedBottomInset(context, AppSpacing.sm);
    final showBoard =
        contentIso != null && !DailyCaSchedule.isWeeklyPaperId(contentIso!);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.sm,
        AppSpacing.xxl,
        bottom,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 5,
                child: _LandscapeCalendarPane(
                  minDate: minDate,
                  today: today,
                  paperIso: paperIso,
                  attempted: attempted,
                  selectedMorning: selectedMorning,
                  visibleMonth: visibleMonth,
                  onMonthChanged: onMonthChanged,
                  onSelected: onSelected,
                ),
              ),
              const SizedBox(width: AppSpacing.xl),
              Expanded(
                flex: 6,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showBoard) ...[
                          Flexible(
                            fit: FlexFit.loose,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.topCenter,
                              child: SizedBox(
                                width: constraints.maxWidth,
                                child: DailyCaYesterdayLeaderboardHero(
                                  contentIso: contentIso!,
                                  compact: true,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                        _AttemptButton(
                          label: attemptLabel,
                          questionCount: questionCount,
                          marks: marks,
                          tall: true,
                          onPressed:
                              launching ||
                                  contentIso == null ||
                                  (selectedIsToday && paperChecking) ||
                                  !selectedOpen
                              ? null
                              : onAttempt,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        const DailyCaStreakCard(),
                        const SizedBox(height: AppSpacing.md),
                        _DayReading(
                          contentDate: contentDate,
                          isToday: selectedIsToday,
                          attempted: selectedAttempted,
                          isRevisionTest: isRevisionTest,
                          onReview: onReview,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        const _LastTestLine(),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LandscapeCalendarPane extends StatelessWidget {
  const _LandscapeCalendarPane({
    required this.minDate,
    required this.today,
    required this.paperIso,
    required this.attempted,
    required this.selectedMorning,
    required this.visibleMonth,
    required this.onMonthChanged,
    required this.onSelected,
  });

  final DateTime minDate;
  final DateTime today;
  final String paperIso;
  final Set<String> attempted;
  final DateTime? selectedMorning;
  final DateTime visibleMonth;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final monthStart = DateTime(visibleMonth.year, visibleMonth.month);
    final minMonth = DateTime(minDate.year, minDate.month);
    final maxMonth = DateTime(today.year, today.month);
    final canPrev = monthStart.isAfter(minMonth);
    final canNext = monthStart.isBefore(maxMonth);
    final selectedIso = selectedMorning == null
        ? null
        : DailyCaSchedule.formatIsoDate(selectedMorning!);
    final selectedLabel = selectedMorning == null
        ? null
        : DateFormat('EEEE, d MMMM', 'en').format(selectedMorning!);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: MaterialLocalizations.of(
                    context,
                  ).previousMonthTooltip,
                  onPressed: canPrev
                      ? () => onMonthChanged(
                          DateTime(monthStart.year, monthStart.month - 1),
                        )
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy', 'en').format(monthStart),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.label().copyWith(
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(context).nextMonthTooltip,
                  onPressed: canNext
                      ? () => onMonthChanged(
                          DateTime(monthStart.year, monthStart.month + 1),
                        )
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: SingleChildScrollView(
                child: DailyCaMonthCalendar(
                  year: monthStart.year,
                  month: monthStart.month,
                  completedDates: attempted,
                  minDate: minDate,
                  nowIst: today,
                  paperIso: paperIso,
                  selectedIso: selectedIso,
                  onDateTap: (iso) {
                    final day = DailyCaSchedule.parseIsoDate(iso);
                    if (DailyCaSchedule.paperIdForQuizMorning(
                          day,
                          referenceIst: today,
                        ) ==
                        null) {
                      AppToast.showText(context, context.l10n.dcaNoTestSunday);
                      return;
                    }
                    onSelected(day);
                  },
                ),
              ),
            ),
            if (selectedLabel != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                selectedLabel,
                textAlign: TextAlign.center,
                style: AppTextStyles.label().copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              if (selectedMorning != null &&
                  DailyCaSchedule.dateOnly(selectedMorning!) ==
                      DailyCaSchedule.dateOnly(today)) ...[
                const SizedBox(height: 4),
                Text(
                  context.l10n.dcaEyebrowToday,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption().copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _AttemptButton extends StatelessWidget {
  const _AttemptButton({
    required this.label,
    required this.questionCount,
    required this.marks,
    required this.onPressed,
    this.tall = false,
  });

  final String label;
  final int questionCount;
  final int marks;
  final VoidCallback? onPressed;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: tall || questionCount > 0 ? 64 : 48,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.label().copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.onPrimary,
                    ),
                  ),
                  if (questionCount > 0)
                    Text(
                      context.l10n.dcaAttemptDetail(questionCount, marks),
                      style: AppTextStyles.caption().copyWith(
                        color: AppColors.onPrimary.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.onPrimary),
          ],
        ),
      ),
    );
  }
}

/// English uses "4th Dec". Other locales use the short calendar date.
String _dayLabel(DateTime day, String locale) {
  if (!locale.startsWith('en')) {
    return DateFormat('d MMM', locale).format(day);
  }
  final n = day.day;
  final suffix = (n >= 11 && n <= 13)
      ? 'th'
      : switch (n % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$n$suffix ${DateFormat('MMM', 'en').format(day)}';
}

class _LastTestLine extends ConsumerWidget {
  const _LastTestLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest = ref.watch(dailyCaLatestAttemptProvider).asData?.value;
    if (latest == null || latest.questionCount <= 0) {
      return const SizedBox.shrink();
    }
    final morning = DailyCaSchedule.isWeeklyPaperId(latest.isoDate)
        ? (DailyCaSchedule.mondayFromWeeklyPaperId(latest.isoDate) ??
              DailyCaSchedule.nowIst())
        : DailyCaSchedule.quizMorningDate(
            DailyCaSchedule.parseIsoDate(latest.isoDate),
          );
    final when = DateFormat('EEE d MMM').format(morning);
    final user = ref.watch(authStateChangesProvider).asData?.value;
    final signedIn = AuthSession.isAccountSignedIn(user);
    final air = signedIn && !DailyCaSchedule.isWeeklyPaperId(latest.isoDate)
        ? ref
              .watch(dailyCaMySubmissionProvider(latest.isoDate))
              .asData
              ?.value
              ?.air
        : null;
    final scheme = Theme.of(context).colorScheme;
    final text = air == null
        ? context.l10n.dcaLastTest(latest.correct, latest.questionCount, when)
        : context.l10n.dcaLastTestRank(
            latest.correct,
            latest.questionCount,
            when,
            air,
          );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 2,
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: AppTextStyles.caption().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}

/// Reading links for the day centered in the date strip.
class _DayReading extends StatelessWidget {
  const _DayReading({
    required this.contentDate,
    required this.isToday,
    required this.attempted,
    required this.isRevisionTest,
    this.onReview,
  });

  final DateTime? contentDate;
  final bool isToday;
  final bool attempted;
  final bool isRevisionTest;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final links = isRevisionTest || contentDate == null
        ? const <DailyCaSourceLink>[]
        : DailyCaSourceLinks.forDate(contentDate!);
    final accent = isDark ? AppColors.infoTextDark : AppColors.infoText;
    final wash = isDark ? AppColors.infoBgDark : AppColors.infoBg;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isRevisionTest
                  ? context.l10n.dcaRevisionLast7Days
                  : isToday
                  ? context.l10n.dcaReviseYesterday
                  : context.l10n.dcaReviseThisDay,
              style: AppTextStyles.label().copyWith(
                fontWeight: FontWeight.w800,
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
              const SizedBox(height: AppSpacing.md),
              for (var i = 0; i < links.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.sm),
                DailyCaSourceLinkRow(link: links[i]),
              ],
            ],
            if (attempted && onReview != null) ...[
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton(
                onPressed: onReview,
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  backgroundColor: wash,
                  minimumSize: const Size.fromHeight(44),
                  side: BorderSide(color: accent.withValues(alpha: 0.35)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                ),
                child: Text(
                  context.l10n.dcaReviewAnswers,
                  style: AppTextStyles.label().copyWith(
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
