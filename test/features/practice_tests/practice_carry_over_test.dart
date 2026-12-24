import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/core/database/user_db.dart';
import 'package:upsc_wars/features/home/widgets/home_practice_section.dart';
import 'package:upsc_wars/features/practice_tests/domain/practice_season.dart';
import 'package:upsc_wars/features/practice_tests/domain/practice_test_splitter.dart';
import 'package:upsc_wars/features/practice_tests/providers/practice_catalog_provider.dart';

void main() {
  late UserDatabase db;

  final season = PracticeSeason(
    year: 2027,
    start: DateTime(2026, 5, 24),
    prelimsDate: DateTime(2027, 5, 23),
  );
  const scope = 'subject:Polity';

  setUp(() async {
    db = UserDatabase(NativeDatabase.memory());
    for (var i = 0; i < 70; i++) {
      await db
          .into(db.questions)
          .insert(
            QuestionsCompanion.insert(
              uuid: 'p$i',
              subject: 'Polity',
              topic: 'Parliament',
              subTopic: 'st',
              questionType: 'direct',
              correctOption: 'a',
              conceptAnchor: 'c',
              conceptsUsed: '[]',
              enDisplayText: const Value('Stem'),
            ),
          );
    }
  });

  tearDown(() async {
    await db.close();
  });

  /// Order both test sizes share for this scope.
  List<String> sortedPool() => splitIntoTests(
    season: 2027,
    scope: scope,
    uuids: [for (var i = 0; i < 70; i++) 'p$i'],
    size: 1000,
  ).single;

  Future<void> completedSession(
    String id,
    String practiceTestId,
    List<String> uuids, {
    Set<String> correct = const {},
    Set<String> skipped = const {},
    DateTime? completedAt,
  }) async {
    await db
        .into(db.sessions)
        .insert(
          SessionsCompanion.insert(
            id: id,
            createdAt: DateTime(2026, 9, 1),
            subject: 'Polity',
            mode: 'exam',
            status: 'completed',
            questionCount: uuids.length,
            isTimed: false,
            practiceTestId: Value(practiceTestId),
            completedAt: Value(completedAt ?? DateTime(2026, 9, 1, 10)),
          ),
        );
    for (var i = 0; i < uuids.length; i++) {
      final u = uuids[i];
      final status = skipped.contains(u)
          ? 'unattempted'
          : correct.contains(u)
          ? 'correct'
          : 'wrong';
      await db
          .into(db.sessionQuestions)
          .insert(
            SessionQuestionsCompanion.insert(
              id: '$id-$i',
              sessionId: id,
              questionUuid: u,
              position: i + 1,
              status: Value(status),
              isCorrect: Value(status == 'correct'),
            ),
          );
    }
  }

  Future<PracticeCatalog> catalog() async => buildPracticeCatalog(
    db,
    season: season,
    structure: await loadPracticeStructure(db, seasonYear: 2027),
    language: 'en',
  );

  test(
    'a finished 25-question test credits the 10-question tests it covers',
    () async {
      final pool = sortedPool();
      final legacyTest1 = pool.sublist(0, 25);
      await completedSession(
        'legacy1',
        '2027/$scope/01',
        legacyTest1,
        correct: pool.sublist(0, 7).toSet(),
        skipped: {pool[12]},
      );

      final tests = (await catalog()).subjectTests['Polity']!;
      expect(tests.first.uuids, pool.sublist(0, 10));

      expect(tests[0].isDone, isTrue);
      expect(tests[0].lastCompleted!.carriedOver, isTrue);
      expect(tests[0].lastCompleted!.sessionId, 'legacy1');
      expect(tests[0].lastCompleted!.score, 7);
      expect(tests[0].lastCompleted!.questionCount, 10);

      // Skipped questions still count: that test was finished.
      expect(tests[1].isDone, isTrue);
      expect(tests[1].lastCompleted!.score, 0);

      // Test 3 reaches into questions the old test 2 held.
      expect(tests[2].isDone, isFalse);
    },
  );

  test('a 10-question completion wins over carried-over credit', () async {
    final pool = sortedPool();
    await completedSession('legacy1', '2027/$scope/01', pool.sublist(0, 25));
    await completedSession(
      'new1',
      practiceTestId(2027, scope, 1),
      pool.sublist(0, 10),
      correct: pool.sublist(0, 10).toSet(),
      completedAt: DateTime(2026, 10, 1),
    );

    final first = (await catalog()).subjectTests['Polity']!.first;
    expect(first.lastCompleted!.sessionId, 'new1');
    expect(first.lastCompleted!.carriedOver, isFalse);
  });

  test('in-progress legacy tests do not count as done', () async {
    final pool = sortedPool();
    await db
        .into(db.sessions)
        .insert(
          SessionsCompanion.insert(
            id: 'running',
            createdAt: DateTime(2026, 9, 1),
            subject: 'Polity',
            mode: 'learning',
            status: 'in_progress',
            questionCount: 25,
            isTimed: false,
            practiceTestId: const Value('2027/$scope/01'),
          ),
        );
    for (var i = 0; i < 25; i++) {
      await db
          .into(db.sessionQuestions)
          .insert(
            SessionQuestionsCompanion.insert(
              id: 'running-$i',
              sessionId: 'running',
              questionUuid: pool[i],
              position: i + 1,
              status: const Value('correct'),
            ),
          );
    }

    final tests = (await catalog()).subjectTests['Polity']!;
    expect(tests.where((t) => t.isDone), isEmpty);
  });

  test('new ids never read as a legacy test of the same number', () {
    expect(practiceTestId(2027, scope, 3), '2027/subject:Polity/t10-03');
    expect(practiceTestId(2027, scope, 3), isNot('2027/subject:Polity/03'));
  });

  test('continue card names the practice test', () {
    expect(
      continueSessionLabel('Polity', null, '2027/subject:Polity/t10-03'),
      'Polity · Test 3',
    );
    expect(
      continueSessionLabel('Polity', null, '2027/topic:Polity:Parliament/02'),
      'Parliament · Test 2',
    );
    expect(continueSessionLabel('Polity', null, null), 'Polity');
  });
}
