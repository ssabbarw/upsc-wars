import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/core/services/app_local_notifications_service.dart';
import 'package:upsc_wars/core/services/daily_practice_reminder_service.dart';

List<ScheduledDrillReminder> build({
  required DateTime now,
  int hour = 19,
  bool practiceCompletedToday = false,
  int streak = 0,
  int? atRiskOffset,
  bool hasMissedQuestions = false,
  bool Function(DateTime day)? skipDay,
}) {
  return DailyPracticeReminderService.buildWindow(
    now: now,
    hour: hour,
    practiceCompletedToday: practiceCompletedToday,
    streak: streak,
    atRiskOffset: atRiskOffset,
    hasMissedQuestions: hasMissedQuestions,
    skipDay: skipDay,
  );
}

void main() {
  group('DailyPracticeReminderService.buildWindow', () {
    test('keeps a full week pending so a lapsed user stays reachable', () {
      final window = build(now: DateTime(2026, 6, 11, 7, 30));

      expect(window, hasLength(DailyPracticeReminderService.windowDays));
      expect(window.first.fireAtLocal, DateTime(2026, 6, 11, 19));
      expect(window.last.fireAtLocal, DateTime(2026, 6, 17, 19));
    });

    test('drops today when the hour has already passed', () {
      final window = build(now: DateTime(2026, 6, 11, 20, 15));

      expect(window.first.fireAtLocal, DateTime(2026, 6, 12, 19));
      expect(window, hasLength(6));
    });

    test('drops today when the drill is done, keeping the rest', () {
      final window = build(
        now: DateTime(2026, 6, 11, 7, 30),
        practiceCompletedToday: true,
      );

      expect(window.first.fireAtLocal, DateTime(2026, 6, 12, 19));
      expect(window, hasLength(6));
    });

    test('assigns distinct ids from the reserved pool', () {
      final window = build(now: DateTime(2026, 6, 11, 7, 30));
      final ids = window.map((r) => r.id).toList();

      expect(ids.toSet(), hasLength(ids.length));
      expect(
        ids,
        everyElement(
          isIn(AppLocalNotificationsService.dailyPracticeReminderWindowIds),
        ),
      );
    });

    test('rolls across a month boundary', () {
      final window = build(now: DateTime(2026, 6, 28, 7, 30));

      expect(window.last.fireAtLocal, DateTime(2026, 7, 4, 19));
    });

    test('leaves paper days to Daily CA and keeps the other days', () {
      final window = build(
        now: DateTime(2026, 6, 11, 7, 30),
        skipDay: (day) => day.weekday != DateTime.sunday,
      );

      expect(
        window.map((r) => r.fireAtLocal.weekday),
        everyElement(DateTime.sunday),
      );
      expect(window.first.fireAtLocal, DateTime(2026, 6, 14, 19));
      expect(window.last.fireAtLocal, DateTime(2026, 6, 21, 19));
    });

    test('points a missed-question slot at that queue', () {
      final window = build(
        now: DateTime(2026, 6, 14, 7, 30),
        hasMissedQuestions: true,
        skipDay: (day) => day.weekday != DateTime.sunday,
      );

      expect(window.first.title, 'Review what you missed');
      expect(window.first.body, contains('got wrong'));
      expect(
        window.first.payload,
        AppLocalNotificationsService.dailyPracticeReminderMissedPayload,
      );
    });

    test('streak expiry still lands on a paper day', () {
      final window = build(
        now: DateTime(2026, 6, 11, 7, 30),
        streak: 5,
        atRiskOffset: 1,
        skipDay: (day) => day.weekday != DateTime.sunday,
      );

      expect(window.first.fireAtLocal, DateTime(2026, 6, 12, 19));
      expect(window.first.title, 'Your 5-day streak ends tonight');
      expect(
        window.skip(1).map((r) => r.fireAtLocal.weekday),
        everyElement(DateTime.sunday),
      );
    });
  });

  group('DailyPracticeReminderService.copyForDayOffset', () {
    ({String title, String body}) copy({
      required int dayOffset,
      int streak = 0,
      int? atRiskOffset,
      bool hasMissedQuestions = false,
    }) {
      return DailyPracticeReminderService.copyForDayOffset(
        dayOffset: dayOffset,
        streak: streak,
        atRiskOffset: atRiskOffset,
        hasMissedQuestions: hasMissedQuestions,
      );
    }

    test('uses the plain drill nudge for the first two days', () {
      expect(copy(dayOffset: 0).title, "Today's Daily Drill");
      expect(copy(dayOffset: 1).title, "Today's Daily Drill");
    });

    test('warns about the streak only on the grace-expiry night', () {
      expect(
        copy(dayOffset: 1, streak: 5, atRiskOffset: 1).title,
        'Your 5-day streak ends tonight',
      );
      expect(
        copy(dayOffset: 0, streak: 5, atRiskOffset: 1).title,
        "Today's Daily Drill",
      );
    });

    test('never claims a streak that is too short to lose', () {
      expect(
        copy(dayOffset: 0, streak: 1, atRiskOffset: 0).title,
        "Today's Daily Drill",
      );
    });

    test('points at missed questions instead of a generic drill', () {
      expect(copy(dayOffset: 0, hasMissedQuestions: true).title,
          'Review what you missed');
      expect(copy(dayOffset: 4, hasMissedQuestions: true).body,
          contains('got wrong'));
    });

    test('streak expiry still wins when questions are waiting', () {
      expect(
        copy(dayOffset: 1, streak: 5, atRiskOffset: 1, hasMissedQuestions: true)
            .title,
        'Your 5-day streak ends tonight',
      );
    });

    test('escalates to restart and then win-back copy', () {
      expect(copy(dayOffset: 2).title, 'Pick your drill back up');
      expect(copy(dayOffset: 2).body, startsWith('2 days off'));
      expect(copy(dayOffset: 3).title, 'Pick your drill back up');
      expect(copy(dayOffset: 4).title, 'Your weak topics are still waiting');
      expect(copy(dayOffset: 6).title, 'Your weak topics are still waiting');
    });
  });
}
