import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/layout/system_insets.dart';
import '../../../core/providers/user_database_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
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
    final paperDate = DailyCaSchedule.expectedPaperContentDate(
      referenceIst: istNow,
    );
    final paperIso = DailyCaSchedule.formatIsoDate(paperDate);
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
    final stripKey = useMemoized(GlobalKey<DailyCaDateStripState>.new);
    final attemptedAsync = ref.watch(dailyCaLocalAttemptedDatesProvider);
    final attempted = attemptedAsync.asData?.value ?? const <String>{};
    final launching = useState(false);
    final compact = MediaQuery.sizeOf(context).height < 760;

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
    final contentIso = contentDate == null
        ? null
        : DailyCaSchedule.formatIsoDate(contentDate);
    final selectedIsToday =
        contentDate != null &&
        DailyCaSchedule.isTodaysPaper(contentDate, referenceIst: istNow);
    final selectedAttempted =
        contentIso != null && attempted.contains(contentIso);
    final selectedOpen =
        contentDate != null &&
        (selectedIsToday
            ? paperLive
            : DailyCaSchedule.isPublishedForDate(
                contentDate,
                referenceIst: istNow,
              ));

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
            IconButton(
              tooltip: context.l10n.dcaEyebrowToday,
              onPressed: () => stripKey.currentState?.jumpToLatest(),
              icon: const Icon(
                Icons.event_available_rounded,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
        body: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? AppSpacing.md : AppSpacing.lg,
            compact ? AppSpacing.sm : AppSpacing.md,
            compact ? AppSpacing.md : AppSpacing.lg,
            0,
          ),
          child: Column(
            children: [
              DailyCaDateStrip(
                key: stripKey,
                days: days,
                today: istNow,
                attemptedContentDates: attempted,
                onSelected: (day) => selectedMorning.value = day,
              ),
              SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(
                    bottom: paddedBottomInset(
                      context,
                      compact ? AppSpacing.sm : AppSpacing.md,
                    ),
                  ),
                  children: [
                    if (contentIso != null)
                      DailyCaYesterdayLeaderboardHero(
                        contentIso: contentIso,
                        compact: compact,
                      ),
                    const SizedBox(height: AppSpacing.xs),
                    SizedBox(
                      width: double.infinity,
                      height: questionCount > 0 ? 64 : 48,
                      child: FilledButton(
                        onPressed:
                            launching.value ||
                                contentIso == null ||
                                (selectedIsToday && paperChecking) ||
                                !selectedOpen
                            ? null
                            : () => unawaited(
                                selectedAttempted
                                    ? openSubmittedPaper(contentIso)
                                    : openDayTest(contentIso, isRevise: false),
                              ),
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
                                    attemptLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyles.label().copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.onPrimary,
                                    ),
                                  ),
                                  if (questionCount > 0)
                                    Text(
                                      context.l10n.dcaAttemptDetail(
                                        questionCount,
                                        marks,
                                      ),
                                      style: AppTextStyles.caption().copyWith(
                                        color: AppColors.onPrimary.withValues(
                                          alpha: 0.85,
                                        ),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.onPrimary,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    const DailyCaStreakCard(),
                    const SizedBox(height: AppSpacing.lg),
                    _DayReading(
                      contentDate: contentDate,
                      isToday: selectedIsToday,
                      attempted: selectedAttempted,
                      onReview: contentIso == null || !selectedAttempted
                          ? null
                          : () => unawaited(openPaperResults(contentIso)),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const _LastTestLine(),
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
    final content = DailyCaSchedule.parseIsoDate(latest.isoDate);
    final morning = DailyCaSchedule.quizMorningDate(content);
    final when = DateFormat('EEE d MMM').format(morning);
    final user = ref.watch(authStateChangesProvider).asData?.value;
    final signedIn = AuthSession.isAccountSignedIn(user);
    final air = signedIn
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
    this.onReview,
  });

  final DateTime? contentDate;
  final bool isToday;
  final bool attempted;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final links = contentDate == null
        ? const <DailyCaSourceLink>[]
        : DailyCaSourceLinks.forDate(contentDate!);
    final accent = isDark ? AppColors.infoTextDark : AppColors.infoText;
    final wash = isDark ? AppColors.infoBgDark : AppColors.infoBg;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isToday
                  ? context.l10n.dcaReviseYesterday
                  : context.l10n.dcaReviseThisDay,
              style: AppTextStyles.label().copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
                height: 1.35,
              ),
            ),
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
