import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:upsc_wars/features/practice_tests/domain/practice_scope.dart';
import 'package:upsc_wars/features/practice_tests/domain/practice_season.dart';
import 'package:upsc_wars/features/practice_tests/providers/practice_catalog_provider.dart';
import 'package:upsc_wars/features/practice_tests/widgets/practice_test_tile.dart';
import 'package:upsc_wars/l10n/app_localizations.dart';

void main() {
  testWidgets(
    'openPracticeTest invalidates catalog safely if tile unmounts while resuming',
    (tester) async {
      var buildCount = 0;
      final showTile = ValueNotifier<bool>(true);
      addTearDown(showTile.dispose);

      final fakeCatalog = PracticeCatalog(
        season: PracticeSeason(
          year: 2027,
          start: DateTime(2026, 6, 1),
          prelimsDate: DateTime(2027, 5, 31),
        ),
        subjectTests: const {},
        topicTests: const {},
        subjectProgress: const {},
        topicProgress: const {},
        topicDisplayNames: const {},
      );

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: ValueListenableBuilder<bool>(
                valueListenable: showTile,
                builder: (context, visible, _) {
                  if (!visible) return const SizedBox.shrink();
                  return Consumer(
                    builder: (context, ref, _) {
                      ref.watch(practiceCatalogProvider);
                      return ElevatedButton(
                        onPressed: () => openPracticeTest(
                          context,
                          ref,
                          subject: 'polity',
                          topic: null,
                          title: 'Polity',
                          test: const PracticeTest(
                            number: 1,
                            testId: '2027/polity/1',
                            uuids: ['q1'],
                            inProgressSessionId: 'session-1',
                          ),
                        ),
                        child: const Text('Resume'),
                      );
                    },
                  );
                },
              ),
            ),
          ),
          GoRoute(
            path: '/test/:id',
            builder: (context, state) => Scaffold(
              body: ElevatedButton(
                onPressed: () => context.pop(),
                child: const Text('Close test'),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      final container = ProviderContainer(
        overrides: [
          practiceCatalogProvider.overrideWith((ref) async {
            buildCount++;
            return fakeCatalog;
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(buildCount, 1);

      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();
      expect(find.text('Close test'), findsOneWidget);

      // Unmount the originating Consumer before returning from /test/:id.
      showTile.value = false;
      await tester.pump();

      await tester.tap(find.text('Close test'));
      await tester.pumpAndSettle();

      // Re-attach a listener to trigger lazy rebuild if invalidated, or read future.
      await container.read(practiceCatalogProvider.future);
      expect(buildCount, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
