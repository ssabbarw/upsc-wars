import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/core/services/daily_ca_reminder_service.dart';

void main() {
  group('DailyCaReminderService.nextReminderLocalTime', () {
    test('books 7 AM the same morning when it has not passed', () {
      // Tuesday 18 Aug 2026, 5 AM — Monday's paper opens at 6.
      expect(
        DailyCaReminderService.nextReminderLocalTime(
          reference: DateTime(2026, 8, 18, 5),
        ),
        DateTime(2026, 8, 18, 7),
      );
    });

    test('rolls to tomorrow once 7 AM has passed', () {
      expect(
        DailyCaReminderService.nextReminderLocalTime(
          reference: DateTime(2026, 8, 18, 9),
        ),
        DateTime(2026, 8, 19, 7),
      );
    });

    test('Sunday evening books Monday morning for Saturday\'s paper', () {
      // Sunday 16 Aug 2026, 9 PM → Monday 17 Aug 7 AM.
      expect(
        DailyCaReminderService.nextReminderLocalTime(
          reference: DateTime(2026, 8, 16, 21),
        ),
        DateTime(2026, 8, 17, 7),
      );
    });

    test('Saturday evening skips Sunday and books Monday morning', () {
      expect(
        DailyCaReminderService.nextReminderLocalTime(
          reference: DateTime(2026, 8, 15, 20),
        ),
        DateTime(2026, 8, 17, 7),
      );
    });
  });

  group('DailyCaReminderService.fireAt', () {
    test('skipToday rolls a still-pending morning to the next paper day', () {
      expect(
        DailyCaReminderService.fireAt(
          reference: DateTime(2026, 8, 18, 5),
          skipToday: true,
        ),
        DateTime(2026, 8, 19, 7),
      );
    });

    test('skipToday is a no-op once today\'s slot has passed', () {
      expect(
        DailyCaReminderService.fireAt(
          reference: DateTime(2026, 8, 18, 9),
          skipToday: true,
        ),
        DailyCaReminderService.nextReminderLocalTime(
          reference: DateTime(2026, 8, 18, 9),
        ),
      );
    });
  });
}
