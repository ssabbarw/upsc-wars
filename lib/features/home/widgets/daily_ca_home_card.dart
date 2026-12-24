import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/providers/user_database_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../daily_ca/daily_ca_admin_constants.dart';
import '../../daily_ca/domain/daily_ca_schedule.dart';
import '../../daily_ca/domain/open_daily_ca_test.dart';
import '../../daily_ca/providers/daily_ca_providers.dart';
import '../providers/home_activation_journey_provider.dart';
import '../providers/today_hub_provider.dart';

enum _CardState { live, done, preparing, closed }

/// Today's Daily CA on Home: one tap from here to question 1.
///
/// Live: start the paper. Done: score, then rank and answers. Before 6 AM, on
/// Sunday, or while the paper is late: when the next one opens, plus
/// yesterday's paper so the card is never a dead end.
class DailyCaHomeCard extends HookConsumerWidget {
  const DailyCaHomeCard({super.key});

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
      context.push(
        ranksOn ? dailyCaResultsRoute(sessionId) : '/results/$sessionId',
      );
    }

    void openHub() => context.push('/daily-ca');

    final untilNext = DailyCaSchedule.timeUntilNextOpen(referenceIst: ist);
    final untilNextLabel = _formatHm(untilNext);

    final String title;
    final String body;
    final String cta;
    final VoidCallback? onCta;
    switch (state) {
      case _CardState.live:
        final newsDay = DateFormat(
          'd MMM',
          Localizations.localeOf(context).toString(),
        ).format(DateTime.parse(paperIso!));
        title = l10n.dcaHomeLiveTitle;
        body = l10n.dcaBasedOnNews(newsDay);
        cta = l10n.dcaHomeStart;
        onCta = () => unawaited(start(paperIso, isRevise: false));
      case _CardState.done:
        final score = latest != null && latest.isoDate == paperIso
            ? latest
            : null;
        title = score == null
            ? l10n.dcaHomeDoneTitleNoScore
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
        body = DailyCaSchedule.isSunday(DailyCaSchedule.dateOnly(ist))
            ? l10n.dcaHomeSundayBody
            : l10n.dcaHomeOpensIn(untilNextLabel);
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

    if (state == _CardState.done) {
      return _DoneStrip(
        bg: bg,
        muted: muted,
        title: title,
        subtitle: body,
        streak: data.streak,
        caShotsEnabled: data.caShotsEnabled,
        onOpenResults: () => unawaited(openResults(paperIso!)),
        onOpenHub: openHub,
        onOpenCaShots: () => context.push('/ca-shot'),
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
                  l10n.dcaHomeEyebrow,
                  style: AppTextStyles.caption().copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              if (data.streak > 0) _StreakChip(days: data.streak),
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
                child: Text(
                  title,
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

class _DoneStrip extends StatelessWidget {
  const _DoneStrip({
    required this.bg,
    required this.muted,
    required this.title,
    required this.subtitle,
    required this.streak,
    required this.caShotsEnabled,
    required this.onOpenResults,
    required this.onOpenHub,
    required this.onOpenCaShots,
  });

  final Color bg;
  final Color muted;
  final String title;
  final String subtitle;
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
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.xl),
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
                  AppSpacing.sm,
                  AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.correct,
                      size: 20,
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
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption().copyWith(
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (streak > 0) ...[
                      const SizedBox(width: AppSpacing.xs),
                      _StreakChip(days: streak),
                    ],
                    const SizedBox(width: AppSpacing.xs),
                    Icon(Icons.chevron_right, size: 20, color: muted),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Wrap(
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
          ),
        ],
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
