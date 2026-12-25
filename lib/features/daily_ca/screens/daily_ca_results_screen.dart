import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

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
import '../../../l10n/l10n.dart';
import '../../results/widgets/session_summary_compact.dart';
import '../data/daily_ca_cloud_service.dart';
import '../providers/daily_ca_providers.dart';
import '../widgets/daily_ca_streak_card.dart';
import '../widgets/daily_ca_yesterday_leaderboard_hero.dart';

/// After a first Daily CA attempt: submit for AIR when ranks are on.
class DailyCaResultsScreen extends HookConsumerWidget {
  const DailyCaResultsScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = useState<_SyncState>(_SyncState.loading);
    final correctCount = useState<int>(0);
    final wrongCount = useState<int>(0);
    final questionCount = useState<int>(0);
    final dateId = useState<String>('');
    final error = useState<String?>(null);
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
          correctCount.value = correct;
          wrongCount.value = wrong;

          final user = FirebaseAuth.instance.currentUser;
          final accountSignedIn = AuthSession.isAccountSignedIn(user);
          final uid = user?.uid;
          final displayName = user?.displayName?.trim();

          if (!ranksOn ||
              !accountSignedIn ||
              uid == null ||
              iso.startsWith('weekly-')) {
            syncState.value = _SyncState.ready;
            return;
          }

          const cloud = DailyCaCloudService();
          // Already submitted (e.g. Review from hub) — load rank, do not re-submit.
          final existing = await cloud.myRank(dateId: iso);
          if (cancelled) return;
          if (existing.ok) {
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
          final sessionRow = await ref
              .read(userDatabaseProvider)
              .sessionsDao
              .getSessionById(sessionId);
          if (cancelled) return;
          final completedAt = sessionRow?.completedAt;
          final int elapsedMs;
          if (sessionRow != null && completedAt != null) {
            elapsedMs = completedAt
                .difference(sessionRow.createdAt)
                .inMilliseconds
                .clamp(0, 2 * 60 * 60 * 1000);
          } else {
            final limit = session.timeLimitSecs ?? 0;
            final remaining = session.savedExamRemainingSecs ?? 0;
            elapsedMs =
                (limit - remaining).clamp(0, limit > 0 ? limit : 0) * 1000;
          }

          final result = await cloud.submit(
            dateId: iso,
            answers: answers,
            elapsedMs: elapsedMs,
            displayName: displayName,
          );
          if (cancelled) return;
          if (!result.ok) {
            syncState.value = _SyncState.ready;
            return;
          }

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
    }, [sessionId, ranksOn, ranksReady]);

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
        body: switch (syncState.value) {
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
          _SyncState.error => Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            child: Column(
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
          ),
          _SyncState.ready => _ReadyBody(
            dateId: dateId.value,
            sessionId: sessionId,
            correct: correctCount.value,
            wrong: wrongCount.value,
            questionCount: questionCount.value,
          ),
        },
      ),
    );
  }
}

class _ReadyBody extends StatelessWidget {
  const _ReadyBody({
    required this.dateId,
    required this.sessionId,
    required this.correct,
    required this.wrong,
    required this.questionCount,
  });

  final String dateId;
  final String sessionId;
  final int correct;
  final int wrong;
  final int questionCount;

  @override
  Widget build(BuildContext context) {
    final skipped = (questionCount - correct - wrong).clamp(0, questionCount);

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, paddedBottomInset(context, 16)),
      children: [
        SessionScoreSummaryCard(
          correct: correct,
          wrong: wrong,
          skipped: skipped,
          total: questionCount,
        ),
        if (dateId.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          DailyCaYesterdayLeaderboardHero(contentIso: dateId),
        ],
        const SizedBox(height: AppSpacing.lg),
        const DailyCaStreakCard(),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          onPressed: () => context.push('/history/$sessionId'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
          ),
          child: Text(context.l10n.dcaReviewAnswers),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          onPressed: () => context.go('/'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            side: BorderSide(color: Theme.of(context).colorScheme.outline),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
          ),
          child: Text(context.l10n.resultsBackToHome),
        ),
      ],
    );
  }
}

enum _SyncState { loading, ready, error }
