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
/// Live: start the test. Done: score, then rank and answers. Before 6 AM, on
/// Sunday, or while the test is late: when the next one opens, plus
/// yesterday's test so the card is never a dead end.
class DailyCaHomeCard extends HookConsumerWidget {
  const DailyCaHomeCard({
    super.key,
    this.showStreak = true,
    this.quietDone = false,
  });

  /// False when the streak is shown elsewhere (tablet landscape header).
  final bool showStreak;

  /// After today's test, skip the louder revise hero and keep the quieter
  /// score + leaderboard card.
  final bool quietDone;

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
    final isRevisionTest =
        paperIso != null &&
        (DailyCaSchedule.isWeeklyPaperId(paperIso) ||
            (ref.watch(dailyCaDayIsFallbackProvider(paperIso)).asData?.value ??
                false));
    final String eyebrow;
    if (isRevisionTest) {
      eyebrow = l10n.dcaHomeEyebrow;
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
        title = l10n.dcaHomeLiveTitle;
        body = isRevisionTest ? l10n.dcaRevisionLast7Days : l10n.dcaHomeMeta;
        cta = l10n.dcaHomeStart;
        onCta = () => unawaited(start(paperIso!, isRevise: false));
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

    if (state == _CardState.done && !data.paperResultsOpened && !quietDone) {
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

    return _HeroCardShell(
      bg: bg,
      builder: (context, fill) => Column(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 22,
            child: Row(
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
                if (showStreak && data.streak > 0)
                  _StreakChip(days: data.streak),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52.8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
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
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            body,
            style: AppTextStyles.bodySm().copyWith(color: muted, height: 1.45),
          ),
          _HeroCtaGap(fill: fill),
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
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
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
    return _HeroCardShell(
      bg: bg,
      builder: (context, fill) => Column(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 22,
            child: Row(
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
          ),
          const SizedBox(height: AppSpacing.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52.8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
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
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.dcaHomeReviseBody,
            style: AppTextStyles.bodySm().copyWith(color: muted, height: 1.45),
          ),
          _HeroCtaGap(fill: fill),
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
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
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

class _HeroCardShell extends StatelessWidget {
  const _HeroCardShell({required this.bg, required this.builder});

  final Color bg;
  final Widget Function(BuildContext context, bool fill) builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fill = constraints.hasBoundedHeight;
        return Container(
          width: double.infinity,
          height: fill ? constraints.maxHeight : null,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: builder(context, fill),
        );
      },
    );
  }
}

class _HeroCtaGap extends StatelessWidget {
  const _HeroCtaGap({required this.fill});

  final bool fill;

  @override
  Widget build(BuildContext context) {
    if (fill) return const Spacer();
    return const SizedBox(height: AppSpacing.lg);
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
