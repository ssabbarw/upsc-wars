import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/question_source_constants.dart';
import '../../../core/database/user_db.dart';
import '../../../core/providers/user_database_provider.dart';
import '../domain/create_get_started_session_use_case.dart';

/// Subject the Home practice pills open on: the last one practised, if any.
final homeLastPracticedSubjectProvider = FutureProvider.autoDispose<String?>((
  ref,
) {
  return ref
      .watch(userDatabaseProvider)
      .sessionsDao
      .latestPracticeTestSubject();
});

/// A test the user left part-way, for the Home "Continue" card.
class HomeContinueSession {
  const HomeContinueSession({required this.session, required this.done});

  final Session session;
  final int done;

  int get total => session.questionCount;
}

/// Older than this, an unfinished test is clutter rather than a reminder.
const _continueWindow = Duration(days: 14);

/// Surfaces with their own resume entry, or that never reopen at `/test/:id`.
const _continueExcludedFeatureKeys = {
  CreateGetStartedSessionUseCase.analyticsKey,
  'mcq_battle',
  'practice_demo_seed',
  QuestionSourceConstants.analyticsTestSeries,
  QuestionSourceConstants.analyticsTestSeriesPractice,
};

const _continueExcludedSubjects = {'daily_war'};

final homeContinueSessionProvider =
    FutureProvider.autoDispose<HomeContinueSession?>((ref) async {
      final db = ref.watch(userDatabaseProvider);
      final hit = await db.sessionsDao.latestResumableSession(
        since: DateTime.now().subtract(_continueWindow),
        excludeFeatureKeys: _continueExcludedFeatureKeys,
        excludeSubjects: _continueExcludedSubjects,
      );
      if (hit == null) return null;
      return HomeContinueSession(session: hit.session, done: hit.done);
    });
