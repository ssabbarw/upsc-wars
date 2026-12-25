import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:upsc_wars/features/daily_ca/widgets/daily_ca_date_strip.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
  });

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

  testWidgets('the latest morning starts selected at the trailing edge', (
    tester,
  ) async {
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
    expect(find.text('17'), findsOneWidget);
  });
}
