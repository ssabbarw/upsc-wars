import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' show TZDateTime;
import 'package:upsc_wars/core/analytics/analytics_events.dart';
import 'package:upsc_wars/core/analytics/analytics_service.dart';
import 'package:upsc_wars/core/analytics/analytics_sink.dart';
import 'package:upsc_wars/core/database/user_db.dart';
import 'package:upsc_wars/core/providers/prefs_provider.dart';
import 'package:upsc_wars/features/test_engine/data/repositories/test_engine_repository_impl.dart';

/// No-op notifications plugin: `submitSession` re-arms local reminders via
/// fire-and-forget futures, which otherwise hit the uninitialized platform
/// interface in tests.
class _FakeAndroidNotifications extends AndroidFlutterLocalNotificationsPlugin {
  @override
  Future<bool> initialize({
    required AndroidInitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async => true;

  @override
  Future<void> zonedSchedule({
    required int id,
    String? title,
    String? body,
    required TZDateTime scheduledDate,
    AndroidNotificationDetails? notificationDetails,
    required AndroidScheduleMode scheduleMode,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {}

  @override
  Future<void> cancel({required int id, String? tag}) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> cancelAllPendingNotifications() async {}

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async =>
      [];

  @override
  Future<void> createNotificationChannel(
    AndroidNotificationChannel notificationChannel,
  ) async {}

  @override
  Future<bool?> areNotificationsEnabled() async => true;

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    AndroidNotificationDetails? notificationDetails,
    String? payload,
  }) async {}
}

class _CountingSink implements AnalyticsSink {
  final events = <AnalyticsEvent>[];

  @override
  Future<void> send(AnalyticsEvent event) async {
    events.add(event);
  }

  int count<T extends AnalyticsEvent>() => events.whereType<T>().length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserDatabase db;
  late _CountingSink sink;
  late TestEngineRepositoryImpl repo;

  setUp(() async {
    FlutterLocalNotificationsPlatform.instance = _FakeAndroidNotifications();
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    db = UserDatabase(NativeDatabase.memory());
    sink = _CountingSink();
    repo = TestEngineRepositoryImpl(
      userDb: db,
      prefsService: prefs,
      // Debug builds skip capture by default; force it on for assertions.
      analytics: AnalyticsService([sink], skipCapture: () => false),
    );

    await db.into(db.questions).insert(
      QuestionsCompanion.insert(
        uuid: 'qu1',
        subject: 'ancient_history',
        topic: 't',
        subTopic: 'st',
        questionType: 'direct',
        correctOption: 'a',
        conceptAnchor: 'c',
        conceptsUsed: '[]',
        enDisplayText: const Value('Stem'),
      ),
    );

    await db.into(db.sessions).insert(
      SessionsCompanion.insert(
        id: 'se1',
        createdAt: DateTime.utc(2026, 2, 1),
        subject: 'ancient_history',
        mode: 'exam',
        status: 'in_progress',
        questionCount: 1,
        isTimed: false,
        practiceTestId: const Value('2027/subject:ancient_history/01'),
        analyticsFeatureKey: const Value('practice_test'),
      ),
    );
    await db.into(db.sessionQuestions).insert(
      SessionQuestionsCompanion.insert(
        id: 'att1',
        sessionId: 'se1',
        questionUuid: 'qu1',
        position: 1,
        selectedOption: const Value('a'),
        isCorrect: const Value(true),
        status: const Value('correct'),
      ),
    );
  });

  tearDown(() async {
    // Let fire-and-forget sync work (stats persist, reminder re-arm) settle
    // before closing the in-memory database.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await db.close();
  });

  test('second submit is a no-op (sequential)', () async {
    await repo.submitSession('se1');
    await repo.submitSession('se1');

    expect(sink.count<PracticeTestCompletedEvent>(), 1);
    expect(sink.count<FeatureCompletedEvent>(), 1);
    expect(sink.count<FirstSessionCompletedEvent>(), 1);
  });

  test('concurrent submits run exactly once', () async {
    await Future.wait([repo.submitSession('se1'), repo.submitSession('se1')]);

    expect(sink.count<PracticeTestCompletedEvent>(), 1);
    expect(sink.count<FeatureCompletedEvent>(), 1);
  });
}
