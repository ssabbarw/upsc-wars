import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:upsc_wars/features/practice_tests/domain/practice_scope.dart';
import 'package:upsc_wars/features/practice_tests/domain/practice_subject_insights.dart';
import 'package:upsc_wars/features/practice_tests/widgets/practice_snapshot_card.dart';
import 'package:upsc_wars/features/practice_tests/widgets/practice_test_list_body.dart';
import 'package:upsc_wars/l10n/app_localizations.dart';

void main() {
  testWidgets('snapshot card scrolls up with the tests grid', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final tests = [
      for (var i = 1; i <= 24; i++)
        PracticeTest(
          number: i,
          testId: 'polity-$i',
          uuids: [for (var q = 0; q < 10; q++) 'q$q'],
        ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: PracticeTestListBody(
              subject: 'polity',
              title: 'Polity',
              tests: tests,
              progress: const PracticeScopeProgress(
                testsDone: 0,
                testsTotal: 24,
                poolSize: 240,
                answered: 0,
                correct: 0,
              ),
              insights: const AsyncData(
                PracticeSubjectInsights(mistakes: [], attemptMore: []),
              ),
              accent: Colors.blue,
              insightsPath: '/insights',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.byType(GridView), findsNothing);

    final snapshot = find.byType(PracticeSnapshotCard);
    expect(snapshot, findsOneWidget);
    final before = tester.getTopLeft(snapshot).dy;

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -80));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(snapshot).dy, lessThan(before));
  });
}
