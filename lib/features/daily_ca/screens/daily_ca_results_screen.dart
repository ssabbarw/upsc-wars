import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/layout/system_insets.dart';
import '../../../core/providers/catalog_providers.dart';
import '../../../core/providers/user_database_provider.dart';
import '../../../core/review/app_review_policy.dart';
import '../../../core/review/app_review_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/auth/ensure_account_sign_in.dart';
import '../data/daily_ca_cloud_service.dart';
import '../domain/daily_ca_rank_models.dart';
import '../domain/daily_ca_schedule.dart';
import '../domain/daily_ca_scoring.dart';
import '../providers/daily_ca_providers.dart';
import '../widgets/daily_ca_streak_card.dart';
import '../widgets/daily_ca_yesterday_leaderboard_hero.dart';
import '../../../l10n/l10n.dart';

/// After a first Daily CA attempt: submit for AIR when ranks are on.
class DailyCaResultsScreen extends HookConsumerWidget {
  const DailyCaResultsScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = useState<_SyncState>(_SyncState.loading);
    final submission = useState<DailyCaSubmission?>(null);
    final localScore = useState<double?>(null);
    final attemptScores = useState<({double first, double latest})?>(null);
    final questionCount = useState<int>(0);
    final dateId = useState<String>('');
    final error = useState<String?>(null);
    final accountAttempt = useState(0);
    final ranksAsync = ref.watch(dailyCaRanksRemoteEnabledProvider);
    final ranksOn = ranksAsync.asData?.value ?? false;
    final ranksReady = !ranksAsync.isLoading;

    useEffect(() {
      if (syncState.value != _SyncState.ready) return null;
      unawaited(
        ref
            .read(appReviewServiceProvider)
            .maybeRequestReview(trigger: AppReviewTrigger.dailyCaCompleted),
      );
      return null;
    }, [syncState.value]);

    useEffect(() {
      var cancelled = false;
      if (!ranksReady) return () {};
      unawaited(() async {
        try {
          final load = await ref.read(loadSessionUseCaseProvider.future);
          final session = await load.execute(sessionId);
          final iso = (session.topic ?? '').trim();
          if (iso.isEmpty) {
            throw StateError('Missing paper date on session');
          }
          if (cancelled) return;
          dateId.value = iso;
          questionCount.value = session.questions.length;
          final tallies = await ref
              .read(userDatabaseProvider)
              .sessionsDao
              .listCompletedDailyCaTallies(iso);
          if (cancelled) return;
          var correct = 0;
          var wrong = 0;
          for (final q in session.questions) {
            final sel = q.selectedOption?.trim();
            if (sel == null || sel.isEmpty) continue;
            if (sel.toLowerCase() == q.correctOption.trim().toLowerCase()) {
              correct++;
            } else {
              wrong++;
            }
          }
          final chronological = [
            for (final tally in tallies)
              DailyCaScoring.pointsForCounts(
                correct: tally.correct,
                wrong: tally.wrong,
              ),
          ];
          if (!tallies.any((tally) => tally.id == sessionId)) {
            chronological.add(
              DailyCaScoring.pointsForCounts(correct: correct, wrong: wrong),
            );
          }
          attemptScores.value = DailyCaScoring.firstAndLatest(chronological);

          final user = FirebaseAuth.instance.currentUser;
          final accountSignedIn = AuthSession.isAccountSignedIn(user);
          final uid = user?.uid;
          final displayName = user?.displayName?.trim();

          DailyCaSubmission submissionFrom(DailyCaSubmitResult result) {
            return DailyCaSubmission(
              uid: uid!,
              mode: result.mode ?? 'live',
              score: result.score ?? 0,
              correct: result.correct ?? 0,
              wrong: result.wrong ?? 0,
              unanswered: result.unanswered ?? 0,
              elapsedMs: result.elapsedMs ?? 0,
              air: result.air,
              percentile: result.percentile,
              participantCount: result.participantCount,
              displayName: displayName,
            );
          }

          void scoreLocally() {
            var correct = 0;
            var wrong = 0;
            for (final q in session.questions) {
              final sel = q.selectedOption?.trim();
              if (sel == null || sel.isEmpty) continue;
              if (sel.toLowerCase() == q.correctOption.trim().toLowerCase()) {
                correct++;
              } else {
                wrong++;
              }
            }
            localScore.value =
                correct * DailyCaScoring.pointsCorrect -
                wrong * DailyCaScoring.pointsWrong;
            syncState.value = _SyncState.ready;
          }

          if (!ranksOn || !accountSignedIn || uid == null) {
            scoreLocally();
            return;
          }

          const cloud = DailyCaCloudService();
          // Already submitted (e.g. Review from hub) — load rank, do not re-submit.
          final existing = await cloud.myRank(dateId: iso);
          if (cancelled) return;
          if (existing.ok) {
            submission.value = submissionFrom(existing);
            ref.invalidate(dailyCaLeaderboardProvider(iso));
            ref.invalidate(dailyCaMySubmissionProvider(iso));
            ref.invalidate(dailyCaLocalAttemptedDatesProvider);
            ref.invalidate(dailyCaLatestAttemptProvider);
            ref.invalidate(dailyCaDayCompletedProvider(iso));
            syncState.value = _SyncState.ready;
            return;
          }

          final answers = <String, String>{};
          for (final q in session.questions) {
            final sel = q.selectedOption?.trim();
            if (sel != null && sel.isNotEmpty) {
              answers[q.uuid] = sel.toLowerCase();
            }
          }
          final limit = session.timeLimitSecs ?? 0;
          final remaining = session.savedExamRemainingSecs ?? 0;
          final elapsedMs =
              ((limit - remaining).clamp(0, limit > 0 ? limit : 0) * 1000);

          final result = await cloud.submit(
            dateId: iso,
            answers: answers,
            elapsedMs: elapsedMs,
            displayName: displayName,
          );
          if (cancelled) return;
          if (!result.ok) {
            scoreLocally();
            return;
          }

          submission.value = submissionFrom(result);
          ref.invalidate(dailyCaLeaderboardProvider(iso));
          ref.invalidate(dailyCaMySubmissionProvider(iso));
          ref.invalidate(dailyCaLocalAttemptedDatesProvider);
          ref.invalidate(dailyCaLatestAttemptProvider);
          ref.invalidate(dailyCaDayCompletedProvider(iso));
          syncState.value = _SyncState.ready;
        } on Object catch (e) {
          if (cancelled) return;
          error.value = e.toString();
          syncState.value = _SyncState.error;
        }
      }());
      return () => cancelled = true;
    }, [sessionId, ranksOn, ranksReady, accountAttempt.value]);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    void leave() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/daily-ca');
      }
    }

    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        context.go('/daily-ca');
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
        ),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: switch (syncState.value) {
            _SyncState.loading => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text(context.l10n.dcaLoadingResults),
                ],
              ),
            ),
            _SyncState.error => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  error.value ?? context.l10n.commonSomethingWrong,
                  style: AppTextStyles.body().copyWith(color: AppColors.wrong),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go('/'),
                  child: const Text('Home'),
                ),
              ],
            ),
            _SyncState.ready => _ReadyBody(
              dateId: dateId.value,
              sessionId: sessionId,
              submission: submission.value,
              localScore: localScore.value,
              attemptScores: attemptScores.value,
              questionCount: questionCount.value,
              ranksOn: ranksOn,
              signedIn: AuthSession.isAccountSignedIn(
                FirebaseAuth.instance.currentUser,
              ),
              onSignIn: () async {
                final ok = await ensureAccountSignedIn(
                  context: context,
                  ref: ref,
                  reason: context.l10n.dcaSignInLeaderboard,
                );
                if (ok) accountAttempt.value++;
              },
            ),
          },
        ),
      ),
    );
  }
}

class _ReadyBody extends ConsumerWidget {
  const _ReadyBody({
    required this.dateId,
    required this.sessionId,
    required this.submission,
    required this.localScore,
    required this.attemptScores,
    required this.questionCount,
    required this.ranksOn,
    required this.signedIn,
    this.onSignIn,
  });

  final String dateId;
  final String sessionId;
  final DailyCaSubmission? submission;
  final double? localScore;
  final ({double first, double latest})? attemptScores;
  final int questionCount;
  final bool ranksOn;
  final bool signedIn;
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final maxPts = DailyCaScoring.maxPoints(questionCount);
    final score = submission?.score ?? localScore;
    final compared = attemptScores == null
        ? null
        : (
            first: submission?.score ?? attemptScores!.first,
            latest: attemptScores!.latest,
          );
    String marks(double points) =>
        '${points.toStringAsFixed(2)}/${maxPts.toStringAsFixed(0)}';
    final ranked = submission?.hasOfficialRank == true;
    final liveProvisional = ranked && submission?.mode == 'live';
    DateTime? content;
    try {
      if (dateId.isNotEmpty) content = DailyCaSchedule.parseIsoDate(dateId);
    } on Object {
      content = null;
    }
    final morning = content == null
        ? null
        : DailyCaSchedule.quizMorningDate(content);
    final headline = morning == null
        ? dateId
        : DateFormat('EEE, d MMM').format(morning).toUpperCase();

    return ListView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, paddedBottomInset(context, 16)),
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: AppTextStyles.caption().copyWith(
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                if (ranked) ...[
                  Text(
                    'ALL-INDIA RANK',
                    style: AppTextStyles.caption().copyWith(
                      letterSpacing: 1,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${submission!.air}',
                    style: AppTextStyles.h1().copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 56,
                      height: 1,
                    ),
                  ),
                  if (submission!.participantCount != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      context.l10n.dcaOfCount(
                        submission!.participantCount ?? 0,
                      ),
                      style: AppTextStyles.body().copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (compared == null)
                    Row(
                      children: [
                        Expanded(
                          child: _Stat(
                            label: 'PERCENTILE',
                            value:
                                submission!.percentile?.toStringAsFixed(1) ??
                                '—',
                          ),
                        ),
                        Expanded(
                          child: _Stat(
                            label: 'SCORE',
                            value: marks(submission!.score),
                          ),
                        ),
                      ],
                    )
                  else ...[
                    _Stat(
                      label: 'PERCENTILE',
                      value: submission!.percentile?.toStringAsFixed(1) ?? '—',
                    ),
                    const SizedBox(height: 12),
                    _ReattemptScores(
                      first: marks(compared.first),
                      latest: marks(compared.latest),
                    ),
                  ],
                  if (liveProvisional) ...[
                    const SizedBox(height: 12),
                    Text(
                      DailyCaScheduleHint.liveCopy(submission!.mode),
                      style: AppTextStyles.bodySm().copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ] else if (submission!.mode == 'unranked') ...[
                    const SizedBox(height: 12),
                    Text(
                      DailyCaScheduleHint.liveCopy(submission!.mode),
                      style: AppTextStyles.bodySm().copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ] else ...[
                  if (compared == null) ...[
                    Text(
                      'SCORE',
                      style: AppTextStyles.caption().copyWith(
                        letterSpacing: 1,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${(score ?? 0).toStringAsFixed(2)}/${maxPts.toStringAsFixed(0)}',
                      style: AppTextStyles.h1().copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 44,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      !ranksOn
                          ? context.l10n.dcaRanksPreview
                          : !signedIn
                          ? context.l10n.dcaSignInRanksHint
                          : submission?.mode == 'unranked'
                          ? context.l10n.dcaUnrankedLocked
                          : context.l10n.dcaSubmitted,
                      style: AppTextStyles.bodySm().copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ] else
                    _ReattemptScores(
                      first: marks(compared.first),
                      latest: marks(compared.latest),
                    ),
                ],
              ],
            ),
          ),
        ),
        if (dateId.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          DailyCaYesterdayLeaderboardHero(contentIso: dateId),
        ],
        const SizedBox(height: AppSpacing.lg),
        const DailyCaStreakCard(),
        const SizedBox(height: AppSpacing.lg),
        if (ranksOn && !signedIn && onSignIn != null) ...[
          FilledButton(
            onPressed: onSignIn,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
            ),
            child: Text(context.l10n.cpSignIn),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton(
          onPressed: () => context.push('/results/$sessionId'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
          ),
          child: Text(context.l10n.dcaReviewAnswers),
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: () => context.go('/daily-ca'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
          ),
          child: Text(context.l10n.commonDone),
        ),
      ],
    );
  }
}

class DailyCaScheduleHint {
  static String liveCopy(String mode) {
    if (mode == 'unranked') {
      return appL10n.dcaLiveUnranked;
    }
    return appL10n.dcaLiveAir;
  }
}

class _ReattemptScores extends StatelessWidget {
  const _ReattemptScores({required this.first, required this.latest});

  final String first;
  final String latest;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.dcaReattempted,
          style: AppTextStyles.bodySm().copyWith(color: muted, height: 1.35),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _Stat(
                label: context.l10n.dcaFirstScore,
                value: first,
                tracked: false,
              ),
            ),
            Expanded(
              child: _Stat(
                label: context.l10n.dcaLatestScore,
                value: latest,
                tracked: false,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          context.l10n.dcaRankFromFirstScore,
          style: AppTextStyles.bodySm().copyWith(color: muted, height: 1.35),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.tracked = true});

  final String label;
  final String value;
  final bool tracked;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.caption().copyWith(
            letterSpacing: tracked ? 0.8 : 0,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTextStyles.h3().copyWith(fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

enum _SyncState { loading, ready, error }
