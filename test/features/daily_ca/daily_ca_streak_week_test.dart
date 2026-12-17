import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/features/daily_ca/domain/daily_ca_streak_week.dart';

void main() {
  test('active dates walk back from the last day, skipping grace', () {
    expect(
      DailyCaStreakWeek.activeDates(
        streak: 3,
        lastActiveIso: '2026-12-17',
        graceIsos: const [],
      ),
      {'2026-12-17', '2026-12-16', '2026-12-15'},
    );

    expect(
      DailyCaStreakWeek.activeDates(
        streak: 3,
        lastActiveIso: '2026-12-17',
        graceIsos: const ['2026-12-16'],
      ),
      {'2026-12-17', '2026-12-15', '2026-12-14'},
    );
  });

  test('a zero streak draws no days', () {
    expect(
      DailyCaStreakWeek.activeDates(
        streak: 0,
        lastActiveIso: '2026-12-17',
        graceIsos: const [],
      ),
      isEmpty,
    );
  });

  test('mondayOf lands on Monday', () {
    expect(
      DailyCaStreakWeek.mondayOf(DateTime(2026, 12, 17)),
      DateTime(2026, 12, 14),
    );
  });
}
