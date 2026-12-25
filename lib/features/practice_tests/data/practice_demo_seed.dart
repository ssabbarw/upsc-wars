import 'dart:math';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/subject_constants.dart';
import '../../../core/database/user_db.dart';
import '../domain/practice_scope.dart';
import '../domain/practice_season.dart';
import '../providers/practice_catalog_provider.dart';

const _uuid = Uuid();
const _options = ['a', 'b', 'c', 'd'];

const kPracticeSeedMinPerSubject = 200;
const kPracticeSeedMaxPerSubject = 250;

/// Confidence + outcome buckets the seeder spreads answers across evenly.
enum PracticeSeedOutcome {
  confidentCorrect('very_sure', true),
  confidentWrong('very_sure', false),
  guessWrong('somewhat_sure', false),
  guessCorrect('somewhat_sure', true);

  const PracticeSeedOutcome(this.confidence, this.isCorrect);

  final String confidence;
  final bool isCorrect;
}

class PracticeSeedSubjectResult {
  const PracticeSeedSubjectResult({
    required this.subject,
    required this.answered,
    required this.sessions,
  });

  final String subject;
  final int answered;
  final int sessions;
}

/// Submits 200–250 random practice-test answers per subject, split evenly
/// between confident-correct, confident-wrong, guess-wrong and guess-correct.
///
/// Rows are tagged `practice_demo_seed` and marked as already backed up, so
/// they never reach the cloud backup.
Future<List<PracticeSeedSubjectResult>> seedPracticeConfidenceMix(
  UserDatabase db, {
  required DateTime prelimsDate,
  Random? random,
}) async {
  final rng = random ?? Random();
  final season = practiceSeasonAt(prelimsDate, DateTime.now());
  final catalog = await loadPracticeCatalog(db, season: season, language: 'en');
  final now = DateTime.now();
  final results = <PracticeSeedSubjectResult>[];

  await db.transaction(() async {
    for (final def in SubjectConstants.ordered) {
      final tests = [
        ...?catalog.subjectTests[def.slug],
      ].where((t) => t.uuids.isNotEmpty).toList()..shuffle(rng);
      if (tests.isEmpty) continue;

      final target =
          kPracticeSeedMinPerSubject +
          rng.nextInt(
            kPracticeSeedMaxPerSubject - kPracticeSeedMinPerSubject + 1,
          );
      final picks = <({PracticeTest test, List<String> uuids})>[];
      var picked = 0;
      for (final test in tests) {
        if (picked >= target) break;
        final take = min(test.uuids.length, target - picked);
        picks.add((test: test, uuids: test.uuids.take(take).toList()));
        picked += take;
      }

      final outcomes = _evenOutcomes(picked, rng);
      final answers = await _correctOptions(db, [
        for (final p in picks) ...p.uuids,
      ]);

      var cursor = 0;
      for (var i = 0; i < picks.length; i++) {
        final pick = picks[i];
        await _submit(
          db,
          subject: def.slug,
          test: pick.test,
          uuids: pick.uuids,
          outcomes: outcomes.sublist(cursor, cursor + pick.uuids.length),
          correctOptions: answers,
          completedAt: now.subtract(Duration(minutes: 30 * (picks.length - i))),
        );
        cursor += pick.uuids.length;
      }
      results.add(
        PracticeSeedSubjectResult(
          subject: def.slug,
          answered: picked,
          sessions: picks.length,
        ),
      );
    }
  });
  return results;
}

/// Deletes every local session, answer, topic / trap stat and revision-queue
/// entry. Bookmarks, highlights and the question bank stay.
Future<void> clearPracticeData(UserDatabase db) async {
  await db.transaction(() async {
    await db.delete(db.questionAttemptRecords).go();
    await db.delete(db.sessionQuestions).go();
    await db.delete(db.sessions).go();
    await db.delete(db.userTopicStats).go();
    await db.delete(db.userTrapStats).go();
    await db.delete(db.revisionQueue).go();
  });
}

List<PracticeSeedOutcome> _evenOutcomes(int count, Random rng) {
  const buckets = PracticeSeedOutcome.values;
  final extra = [...buckets]..shuffle(rng);
  final list = [
    for (var i = 0; i < count - count % buckets.length; i++)
      buckets[i % buckets.length],
    ...extra.take(count % buckets.length),
  ]..shuffle(rng);
  return list;
}

Future<Map<String, String>> _correctOptions(
  UserDatabase db,
  List<String> uuids,
) async {
  final out = <String, String>{};
  const chunk = 500;
  for (var i = 0; i < uuids.length; i += chunk) {
    final ids = uuids.sublist(i, min(i + chunk, uuids.length));
    final rows =
        await (db.selectOnly(db.questions)
              ..addColumns([db.questions.uuid, db.questions.correctOption])
              ..where(db.questions.uuid.isIn(ids)))
            .get();
    for (final row in rows) {
      out[row.read(db.questions.uuid)!] = row
          .read(db.questions.correctOption)!
          .toLowerCase();
    }
  }
  return out;
}

Future<void> _submit(
  UserDatabase db, {
  required String subject,
  required PracticeTest test,
  required List<String> uuids,
  required List<PracticeSeedOutcome> outcomes,
  required Map<String, String> correctOptions,
  required DateTime completedAt,
}) async {
  final sessionId = _uuid.v4();
  final score = outcomes.where((o) => o.isCorrect).length;
  await db.sessionsDao.insertSession(
    SessionsCompanion.insert(
      id: sessionId,
      createdAt: completedAt.subtract(Duration(minutes: uuids.length)),
      completedAt: Value(completedAt),
      subject: subject,
      mode: 'learning',
      status: 'completed',
      questionCount: uuids.length,
      score: Value(score),
      isTimed: false,
      language: const Value('en'),
      analyticsFeatureKey: const Value('practice_demo_seed'),
      practiceTestId: Value(test.testId),
      synced: const Value(true),
      backedUpAt: Value(completedAt),
    ),
  );
  for (var i = 0; i < uuids.length; i++) {
    final outcome = outcomes[i];
    final correct = correctOptions[uuids[i]] ?? 'a';
    final selected = outcome.isCorrect
        ? correct
        : _options.firstWhere((o) => o != correct);
    await db.sessionQuestionsDao.insertSessionQuestion(
      SessionQuestionsCompanion.insert(
        id: _uuid.v4(),
        sessionId: sessionId,
        questionUuid: uuids[i],
        position: i + 1,
        selectedOption: Value(selected),
        isCorrect: Value(outcome.isCorrect),
        status: Value(outcome.isCorrect ? 'correct' : 'wrong'),
        timeSpentSecs: const Value(45),
        attemptedAt: Value(completedAt),
        confidence: Value(outcome.confidence),
      ),
    );
  }
}
