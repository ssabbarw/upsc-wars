import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/features/daily_ca/widgets/daily_ca_date_strip.dart';

void main() {
  testWidgets('tapping a date keeps that date selected', (tester) async {
    final days = [
      for (final day in [8, 9, 10, 11, 12, 14, 15, 16, 17])
        DateTime(2026, 12, day),
    ];
    final selected = <DateTime>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyCaDateStrip(
            days: days,
            attemptedContentDates: const {},
            onSelected: selected.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(selected.last, DateTime(2026, 12, 17));

    await tester.tap(find.text('14'));
    await tester.pumpAndSettle();

    expect(selected.last, DateTime(2026, 12, 14));
  });

  testWidgets('a sideways drag moves one date and stays there', (tester) async {
    final days = [
      for (final day in [8, 9, 10, 11, 12, 14, 15, 16, 17])
        DateTime(2026, 12, day),
    ];
    final selected = <DateTime>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyCaDateStrip(
            days: days,
            attemptedContentDates: const {},
            onSelected: selected.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(selected.last, DateTime(2026, 12, 17));

    await tester.drag(find.byType(DailyCaDateStrip), const Offset(160, 0));
    await tester.pumpAndSettle();

    expect(selected.last, DateTime(2026, 12, 16));
  });
}
