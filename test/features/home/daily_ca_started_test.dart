import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/core/constants/question_source_constants.dart';
import 'package:upsc_wars/core/database/user_db.dart';

void main() {
  late UserDatabase db;

  setUp(() => db = UserDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  const dailyCaKeys = [
    QuestionSourceConstants.analyticsDailyCurrentAffairs,
    QuestionSourceConstants.analyticsDailyCurrentAffairsRevise,
  ];

  Future<void> session(String id, String? featureKey, String status) => db
      .into(db.sessions)
      .insert(
        SessionsCompanion.insert(
          id: id,
          createdAt: DateTime(2026, 12, 24),
          subject: QuestionSourceConstants.dailyCaSessionSubject,
          mode: 'exam',
          status: status,
          questionCount: 10,
          isTimed: true,
          analyticsFeatureKey: Value(featureKey),
        ),
      );

  test('an unfinished Daily CA paper counts as started', () async {
    expect(await db.sessionsDao.hasSessionWithFeatureKeys(dailyCaKeys), false);
    await session(
      's1',
      QuestionSourceConstants.analyticsDailyCurrentAffairs,
      'in_progress',
    );
    expect(await db.sessionsDao.hasSessionWithFeatureKeys(dailyCaKeys), true);
  });

  test('other tests do not count', () async {
    await session('s1', 'practice_test', 'completed');
    await session('s2', null, 'completed');
    expect(await db.sessionsDao.hasSessionWithFeatureKeys(dailyCaKeys), false);
  });
}
