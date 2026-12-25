import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:upsc_wars/features/daily_ca/domain/daily_ca_rank_models.dart';
import 'package:upsc_wars/features/daily_ca/widgets/daily_ca_leaderboard_view.dart';
import 'package:upsc_wars/features/daily_ca/widgets/daily_ca_rank_profile.dart';
import 'package:upsc_wars/features/home/providers/auth_providers.dart';
import 'package:upsc_wars/l10n/app_localizations.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
  });

  const lb = DailyCaLeaderboard(
    dateId: '2026-12-24',
    participantCount: 4,
    questionCount: 10,
    top: [
      DailyCaLeaderboardEntry(
        uid: 'a',
        displayName: 'Shishupal Arya',
        score: 12,
        elapsedMs: 1000,
        air: 1,
      ),
      DailyCaLeaderboardEntry(
        uid: 'b',
        displayName: 'Hima',
        score: 9.33,
        elapsedMs: 1100,
        air: 2,
      ),
      DailyCaLeaderboardEntry(
        uid: 'c',
        displayName: 'vidyasagar chelle',
        score: 6.67,
        elapsedMs: 1200,
        air: 3,
      ),
      DailyCaLeaderboardEntry(
        uid: 'd',
        displayName: 'Monik',
        score: -0.67,
        elapsedMs: 1300,
        air: 4,
      ),
    ],
  );

  Future<void> pumpRanks(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateChangesProvider.overrideWith((ref) => Stream.value(null)),
          dailyCaRankProfilesProvider.overrideWith((ref, key) async => {}),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: MediaQueryData(size: size),
            child: const Scaffold(
              body: DailyCaLeaderboardView(
                lb: lb,
                dateId: '2026-12-24',
                myUid: 'b',
                questionCount: 10,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('portrait keeps the podium above the rank list', (tester) async {
    await pumpRanks(tester, const Size(390, 844));

    expect(tester.takeException(), isNull);
    final date = tester.getTopLeft(find.text('24 DEC 2026'));
    final fourth = tester.getTopLeft(find.text('Monik'));
    expect(date.dy, lessThan(fourth.dy));
  });

  testWidgets('landscape tablet puts the podium beside the rank list', (
    tester,
  ) async {
    await pumpRanks(tester, const Size(1280, 800));

    expect(tester.takeException(), isNull);
    expect(find.text('24 DEC 2026'), findsOneWidget);
    expect(find.text('4 joined'), findsOneWidget);
    expect(find.text('All ranks'), findsOneWidget);
    expect(find.text('Rank'), findsOneWidget);
    expect(find.text('Name'), findsOneWidget);
    expect(find.text('Score'), findsOneWidget);
    expect(find.text('Monik'), findsOneWidget);

    final date = tester.getCenter(find.text('24 DEC 2026'));
    final fourth = tester.getCenter(find.text('Monik'));
    final title = tester.getCenter(find.text('All ranks'));
    expect(date.dx, lessThan(fourth.dx));
    expect(title.dx, greaterThan(date.dx));
    expect(title.dy, lessThan(fourth.dy));

    final score = tester.getTopRight(find.text('-0.67/20'));
    final name = tester.getTopLeft(find.text('Monik'));
    expect(score.dx - name.dx, lessThan(560));
  });
}
