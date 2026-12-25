import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/constants/daily_drill_constants.dart';
import '../../../core/constants/pyq_constants.dart';
import '../../../core/providers/user_database_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/test_config_bottom_sheet.dart';
import '../../daily_ca/daily_ca_admin_constants.dart';
import '../../daily_ca/domain/daily_ca_schedule.dart';
import '../../daily_ca/domain/open_daily_ca_test.dart';
import '../../daily_ca/providers/daily_ca_providers.dart';
import '../domain/daily_revision.dart';
import '../providers/daily_drill_provider.dart';
import '../providers/home_activation_journey_provider.dart';
import '../providers/today_hub_provider.dart';

enum _CardState { live, done, preparing, closed }

/// Today's Daily CA on Home: one tap from here to question 1.
///
/// Live: start the test. Done: score, then rank and answers. Before 6 AM, on
/// Sunday, or while the test is late: when the next one opens, plus
/// yesterday's test so the card is never a dead end.
class DailyCaHomeCard extends HookConsumerWidget {
  const DailyCaHomeCard({super.key, this.showStreak = true});

  /// False when the streak is shown elsewhere (tablet landscape header).
  final bool showStreak;

  static final Set<String> _shownThisRun = {};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(todayHubProvider);
    final tick = useState(0);
    useEffect(() {
      final t = Timer.periodic(
        const Duration(seconds: 30),
        (_) => tick.value++,
      );
      return t.cancel;
    }, const []);
    final launching = useState(false);

    final ist = DailyCaSchedule.nowIst();
    final paperIso = data.paperDateIso;
    final minDate = ref.watch(dailyCaCalendarMinDateProvider).asData?.value;
    final previous = DailyCaSchedule.previousPaperQuizContentDate(
      referenceIst: ist,
    );
    final previousIso =
        previous == null ||
            (minDate != null &&
                !DailyCaSchedule.isOnOrAfterMinDate(previous, minDate))
        ? null
        : DailyCaSchedule.formatIsoDate(previous);
    final previousDone = previousIso == null
        ? false
        : ref.watch(dailyCaDayCompletedProvider(previousIso)).asData?.value ??
              false;

    final state = paperIso != null && data.paperLive
        ? (data.paperCompleted ? _CardState.done : _CardState.live)
        : paperIso != null
        ? _CardState.preparing
        : _CardState.closed;

    final prefetchIso = switch (state) {
      _CardState.live => paperIso,
      _CardState.done => null,
      _CardState.preparing ||
      _CardState.closed => previousDone ? null : previousIso,
    };
    useEffect(() {
      final iso = prefetchIso;
      if (iso == null || !data.caEnabled) return null;
      unawaited(
        ref
            .read(dailyCaRepositoryProvider)
            .ensureCachedForDate(iso)
            .then<void>((_) {}, onError: (Object _) {}),
      );
      return null;
    }, [prefetchIso, data.caEnabled]);

    final shownKey = '${state.name}|${paperIso ?? previousIso}';
    useEffect(() {
      if (!data.caEnabled || data.paperChecking) return null;
      if (!_shownThisRun.add(shownKey)) return null;
      unawaited(
        Analytics.track(
          ref,
          DailyCaHomeCardShownEvent(
            state: state == _CardState.preparing ? 'closed' : state.name,
          ),
        ),
      );
      return null;
    }, [shownKey, data.caEnabled, data.paperChecking]);

    if (!data.caEnabled) return const SizedBox.shrink();

    final l10n = context.l10n;
    final latest = ref.watch(dailyCaLatestAttemptProvider).asData?.value;

    void refreshAfterTest() {
      ref.invalidate(dailyCaLocalAttemptedDatesProvider);
      ref.invalidate(dailyCaLatestAttemptProvider);
      ref.invalidate(todayHubProvider);
      ref.invalidate(homeActivationJourneyProvider);
    }

    Future<void> start(String iso, {required bool isRevise}) async {
      if (launching.value) return;
      launching.value = true;
      try {
        await startDailyCaTest(
          context: context,
          ref: ref,
          isoDate: iso,
          isRevise: isRevise,
          source: 'home_card',
          onFinished: refreshAfterTest,
        );
      } finally {
        if (context.mounted) launching.value = false;
      }
    }

    Future<void> openResults(String iso) async {
      final db = ref.read(userDatabaseProvider);
      final sessionId = await db.sessionsDao.getLatestCompletedDailyCaSessionId(
        iso,
      );
      if (!context.mounted || sessionId == null) return;
      final ranksOn =
          ref.read(dailyCaRanksRemoteEnabledProvider).asData?.value ?? false;
      await context.push(
        ranksOn ? dailyCaResultsRoute(sessionId) : '/results/$sessionId',
      );
      if (context.mounted) {
        refreshAfterTest();
      }
    }

    void openHub() => context.push('/daily-ca');

    final untilNext = DailyCaSchedule.timeUntilNextOpen(referenceIst: ist);
    final untilNextLabel = _formatHm(untilNext);

    final String title;
    final String body;
    final String cta;
    final VoidCallback? onCta;
    final isWeekly =
        paperIso != null && DailyCaSchedule.isWeeklyPaperId(paperIso);
    final String eyebrow;
    if (isWeekly) {
      eyebrow = l10n.dcaHomeBasedOnLastWeek;
    } else if (paperIso != null) {
      final newsDay = DateFormat(
        'd MMM',
        Localizations.localeOf(context).toString(),
      ).format(DateTime.parse(paperIso));
      eyebrow = l10n.dcaHomeBasedOnNews(newsDay);
    } else {
      eyebrow = l10n.dcaHomeEyebrow;
    }

    switch (state) {
      case _CardState.live:
        title = isWeekly ? l10n.dcaHomeWeeklyLiveTitle : l10n.dcaHomeLiveTitle;
        body = isWeekly ? l10n.dcaWeeklyRevisionBody : l10n.dcaHomeMeta;
        cta = l10n.dcaHomeStart;
        onCta = () => unawaited(start(paperIso!, isRevise: false));
      case _CardState.done:
        final score = latest != null && latest.isoDate == paperIso
            ? latest
            : null;
        title = score == null
            ? (isWeekly
                  ? l10n.dcaHomeWeeklyLiveTitle
                  : l10n.dcaHomeDoneTitleNoScore)
            : l10n.dcaHomeDoneTitle(score.correct, score.questionCount);
        body = l10n.dcaHomeNextIn(untilNextLabel);
        cta = l10n.dcaHomeSeeRank;
        onCta = () => unawaited(openResults(paperIso!));
      case _CardState.preparing:
        title = l10n.dcaHomePreparingTitle;
        body = l10n.dcaHomePreparingBody;
        (cta, onCta) = _fallbackCta(
          l10n,
          previousIso,
          previousDone,
          start,
          openHub,
        );
      case _CardState.closed:
        title = l10n.dcaHomeNextOpens;
        body = DailyCaSchedule.isQuizMorning(DailyCaSchedule.dateOnly(ist))
            ? l10n.dcaHomeOpensIn(untilNextLabel)
            : l10n.dcaHomeSundayBody;
        (cta, onCta) = _fallbackCta(
          l10n,
          previousIso,
          previousDone,
          start,
          openHub,
        );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.infoBgDark : AppColors.infoText;
    final muted = Colors.white.withValues(alpha: 0.72);
    final loading = launching.value || data.paperChecking;

    Future<void> openIncorrectsConfig() async {
      if (launching.value) return;
      launching.value = true;
      try {
        final db = ref.read(userDatabaseProvider);
        final available = data.revisionWrongCount;
        final n = DailyRevision.randomTestSize(available);
        final uuids = await DailyRevision.queryRandomWrongUuids(db, limit: n);
        if (!context.mounted) return;
        if (uuids.isEmpty) return;
        launching.value = false;
        await showTestConfigBottomSheet(
          context: context,
          useRootNavigator: true,
          args: TestConfigSheetArgs(
            subject: DailyRevision.sessionSubject,
            subjectDisplayName: l10n.homeRevisionRandomWillStart(uuids.length),
            fixedQuestionSetLabel: l10n.revisionIncorrectMcqs,
            availableQuestionCount: uuids.length,
            topicCountWhenSubjectOnly: 1,
            lockedQuestionCount: uuids.length,
            specificQuestionUuids: uuids,
            analyticsFeatureKey: DailyDrillConstants.analyticsKey,
            onSessionCreated: (sessionId) async {
              await context.push('/test/$sessionId');
              if (context.mounted) {
                ref.invalidate(dailyDrillProvider);
                ref.invalidate(todayHubProvider);
              }
            },
          ),
        );
      } finally {
        if (context.mounted) launching.value = false;
      }
    }

    Future<void> openPyqDrillConfig() async {
      if (launching.value) return;
      launching.value = true;
      try {
        final db = ref.read(userDatabaseProvider);
        final subject = PyqConstants.subjectSlugForYear('2025');
        final questions = await db.questionsDao.getBySubjectPaperOrder(subject);
        if (!context.mounted) return;
        if (questions.isEmpty) {
          launching.value = false;
          context.push('/pyq-year/2025');
          return;
        }
        final pool = questions.map((q) => q.uuid).toList()..shuffle(Random());
        final uuids = pool.take(10).toList();
        launching.value = false;
        await showTestConfigBottomSheet(
          context: context,
          useRootNavigator: true,
          args: TestConfigSheetArgs(
            subject: subject,
            subjectDisplayName: l10n.dcaHomePyqDrillTitle,
            fixedQuestionSetLabel: l10n.dcaHomePyqDrillLabel(uuids.length),
            availableQuestionCount: uuids.length,
            topicCountWhenSubjectOnly: 1,
            lockedQuestionCount: uuids.length,
            specificQuestionUuids: uuids,
            analyticsFeatureKey: 'pyq_home_power_drill',
            onSessionCreated: (sessionId) async {
              await context.push('/test/$sessionId');
              if (context.mounted) {
                ref.invalidate(dailyDrillProvider);
                ref.invalidate(todayHubProvider);
              }
            },
          ),
        );
      } finally {
        if (context.mounted) launching.value = false;
      }
    }

    if (state == _CardState.done) {
      if (!data.paperResultsOpened) {
        return _DoneReviseHeroCard(
          bg: bg,
          muted: muted,
          eyebrow: eyebrow,
          scoreTitle: title,
          streak: showStreak ? data.streak : 0,
          caShotsEnabled: data.caShotsEnabled,
          onOpenResults: () => unawaited(openResults(paperIso!)),
          onOpenHub: openHub,
          onOpenCaShots: () => context.push('/ca-shot'),
        );
      }

      final hasEnoughIncorrects = data.revisionWrongCount >= 1000000;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NextUpHeroCard(
            bg: bg,
            muted: muted,
            eyebrow: hasEnoughIncorrects
                ? l10n.dcaHomeNextMistakeEyebrow
                : l10n.dcaHomeNextPyqEyebrow,
            title: hasEnoughIncorrects
                ? l10n.dcaHomeNextMistakeTitle
                : l10n.dcaHomeNextPyqTitle,
            body: hasEnoughIncorrects
                ? l10n.dcaHomeNextMistakeBody(data.revisionWrongCount)
                : l10n.dcaHomeNextPyqBodyZero,
            cta: hasEnoughIncorrects
                ? l10n.dcaHomeNextMistakeCta
                : l10n.dcaHomeNextPyqCta,
            loading: launching.value,
            onCta: hasEnoughIncorrects
                ? () => unawaited(openIncorrectsConfig())
                : () => unawaited(openPyqDrillConfig()),
          ),
          const SizedBox(height: AppSpacing.sm),
          _DoneStrip(
            eyebrow: eyebrow,
            title: title,
            subtitle: body,
            seeRankLabel: cta,
            streak: showStreak ? data.streak : 0,
            caShotsEnabled: data.caShotsEnabled,
            onOpenResults: () => unawaited(openResults(paperIso!)),
            onOpenHub: openHub,
            onOpenCaShots: () => context.push('/ca-shot'),
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  eyebrow,
                  style: AppTextStyles.caption().copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (showStreak && data.streak > 0) _StreakChip(days: data.streak),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              if (state == _CardState.done) ...[
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.correct,
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
              Expanded(
                child: _CaTitleText(
                  title: title,
                  style: AppTextStyles.h1().copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            body,
            style: AppTextStyles.bodySm().copyWith(color: muted, height: 1.45),
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: loading ? null : onCta,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.primary.withValues(
                  alpha: 0.6,
                ),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
              child: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            cta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.label().copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        const Icon(Icons.arrow_forward_rounded, size: 16),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _CardLink(
                label: l10n.dcaHomeLeaderboardLink,
                color: muted,
                onTap: openHub,
              ),
              if (data.caShotsEnabled)
                _CardLink(
                  label: l10n.todayQueueCaShots,
                  icon: Icons.bolt_rounded,
                  color: muted,
                  onTap: () => context.push('/ca-shot'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

(String, VoidCallback) _fallbackCta(
  AppLocalizations l10n,
  String? previousIso,
  bool previousDone,
  Future<void> Function(String iso, {required bool isRevise}) start,
  VoidCallback openHub,
) {
  if (previousIso != null && !previousDone) {
    return (
      l10n.dcaHomeTryYesterday,
      () => unawaited(start(previousIso, isRevise: false)),
    );
  }
  return (l10n.dcaHomePastPapers, openHub);
}

/// `14h 20m`, or `20m` under an hour.
String _formatHm(Duration d) {
  final total = d.isNegative ? 0 : d.inMinutes;
  final h = total ~/ 60;
  final m = total % 60;
  return h > 0 ? '${h}h ${m}m' : '${m}m';
}

class _DoneReviseHeroCard extends StatelessWidget {
  const _DoneReviseHeroCard({
    required this.bg,
    required this.muted,
    required this.eyebrow,
    required this.scoreTitle,
    required this.streak,
    required this.caShotsEnabled,
    required this.onOpenResults,
    required this.onOpenHub,
    required this.onOpenCaShots,
  });

  final Color bg;
  final Color muted;
  final String eyebrow;
  final String scoreTitle;
  final int streak;
  final bool caShotsEnabled;
  final VoidCallback onOpenResults;
  final VoidCallback onOpenHub;
  final VoidCallback onOpenCaShots;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  eyebrow,
                  style: AppTextStyles.caption().copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (streak > 0) _StreakChip(days: streak),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.correct,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  scoreTitle,
                  style: AppTextStyles.h1().copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.dcaHomeReviseBody,
            style: AppTextStyles.bodySm().copyWith(color: muted, height: 1.45),
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: onOpenResults,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      l10n.dcaHomeSeeRankAndRevise,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.label().copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(Icons.arrow_forward_rounded, size: 16),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _CardLink(
                label: l10n.dcaHomeLeaderboardLink,
                color: muted,
                onTap: onOpenHub,
              ),
              if (caShotsEnabled)
                _CardLink(
                  label: l10n.todayQueueCaShots,
                  icon: Icons.bolt_rounded,
                  color: muted,
                  onTap: onOpenCaShots,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NextUpHeroCard extends StatelessWidget {
  const _NextUpHeroCard({
    required this.bg,
    required this.muted,
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.cta,
    required this.loading,
    required this.onCta,
  });

  final Color bg;
  final Color muted;
  final String eyebrow;
  final String title;
  final String body;
  final String cta;
  final bool loading;
  final VoidCallback onCta;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            eyebrow,
            style: AppTextStyles.caption().copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            title,
            style: AppTextStyles.h1().copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 22,
              height: 1.2,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            body,
            style: AppTextStyles.bodySm().copyWith(color: muted, height: 1.45),
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: loading ? null : onCta,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.primary.withValues(
                  alpha: 0.6,
                ),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
              child: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            cta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.label().copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        const Icon(Icons.arrow_forward_rounded, size: 16),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DoneStrip extends StatelessWidget {
  const _DoneStrip({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.seeRankLabel,
    required this.streak,
    required this.caShotsEnabled,
    required this.onOpenResults,
    required this.onOpenHub,
    required this.onOpenCaShots,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final String seeRankLabel;
  final int streak;
  final bool caShotsEnabled;
  final VoidCallback onOpenResults;
  final VoidCallback onOpenHub;
  final VoidCallback onOpenCaShots;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final chipBg = isDark
        ? AppColors.surfaceSecondaryDark
        : AppColors.surfaceSecondaryLight;
    final correctBg = isDark ? AppColors.correctBgDark : AppColors.correctBg;
    final correctText = isDark
        ? AppColors.correctTextDark
        : AppColors.correctText;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: borderColor, width: 0.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: AppColors.transparent,
            child: InkWell(
              onTap: onOpenResults,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            eyebrow,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption().copyWith(
                              color: correctText,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (streak > 0) ...[
                          const SizedBox(width: AppSpacing.xs),
                          Container(
                            padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.warningBgDark
                                  : AppColors.warningBg,
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.local_fire_department_rounded,
                                  size: 14,
                                  color: AppColors.warning,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  l10n.dcaHomeStreak(streak),
                                  style: AppTextStyles.caption().copyWith(
                                    color: isDark
                                        ? AppColors.warningTextDark
                                        : AppColors.warningText,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: correctBg,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            color: AppColors.correct,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.label().copyWith(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.caption().copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Divider(height: 1, thickness: 0.5, color: borderColor),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                _DoneActionChip(
                  label: seeRankLabel,
                  icon: Icons.leaderboard_rounded,
                  bg: correctBg,
                  fg: correctText,
                  iconColor: AppColors.correct,
                  onTap: onOpenResults,
                ),
                _DoneActionChip(
                  label: l10n.dcaHomeLeaderboardLink,
                  icon: Icons.history_rounded,
                  bg: chipBg,
                  fg: scheme.onSurfaceVariant,
                  onTap: onOpenHub,
                ),
                if (caShotsEnabled)
                  _DoneActionChip(
                    label: l10n.todayQueueCaShots,
                    icon: Icons.bolt_rounded,
                    bg: chipBg,
                    fg: scheme.onSurfaceVariant,
                    iconColor: AppColors.warning,
                    onTap: onOpenCaShots,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DoneActionChip extends StatelessWidget {
  const _DoneActionChip({
    required this.label,
    required this.icon,
    required this.bg,
    required this.fg,
    required this.onTap,
    this.iconColor,
  });

  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;
  final Color? iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: iconColor ?? fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: AppTextStyles.caption().copyWith(
                  color: fg,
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

class _CardLink extends StatelessWidget {
  const _CardLink({
    required this.label,
    required this.color,
    required this.onTap,
    this.icon,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(foregroundColor: color),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: AppColors.warning),
            const SizedBox(width: 2),
          ],
          Text(label, style: AppTextStyles.labelSm().copyWith(color: color)),
          Icon(Icons.chevron_right, size: 18, color: color),
        ],
      ),
    );
  }
}

/// Headline with the localized “current affairs” phrase in a highlight color.
class _CaTitleText extends StatelessWidget {
  const _CaTitleText({required this.title, required this.style});

  final String title;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final phrase = context.l10n.dcaHomeCurrentAffairsPhrase;
    final index = title.toLowerCase().indexOf(phrase.toLowerCase());
    if (index < 0) {
      return Text(title, style: style);
    }
    final highlight = style.copyWith(color: AppColors.summaryOrange);
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: title.substring(0, index)),
          TextSpan(
            text: title.substring(index, index + phrase.length),
            style: highlight,
          ),
          TextSpan(text: title.substring(index + phrase.length)),
        ],
      ),
    );
  }
}

class _StreakChip extends StatelessWidget {
  const _StreakChip({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.local_fire_department_rounded,
            size: 14,
            color: AppColors.warning,
          ),
          const SizedBox(width: 2),
          Text(
            context.l10n.dcaHomeStreak(days),
            style: AppTextStyles.caption().copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
