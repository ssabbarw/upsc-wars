import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:upsc_wars/core/analytics/analytics_service.dart';
import 'package:upsc_wars/core/database/user_db.dart';
import 'package:upsc_wars/core/providers/analytics_provider.dart';
import 'package:upsc_wars/core/providers/user_database_provider.dart';
import 'package:upsc_wars/core/theme/app_spacing.dart';
import 'package:upsc_wars/core/theme/app_theme.dart';
import 'package:upsc_wars/features/daily_ca/domain/daily_ca_schedule.dart';
import 'package:upsc_wars/features/daily_ca/providers/daily_ca_providers.dart';
import 'package:upsc_wars/features/home/providers/home_pyq_hero_provider.dart';
import 'package:upsc_wars/features/home/providers/today_hub_provider.dart';
import 'package:upsc_wars/features/home/widgets/daily_ca_home_card.dart';
import 'package:upsc_wars/features/home/widgets/home_hero_pager.dart';
import 'package:upsc_wars/l10n/app_localizations.dart';

TodayHubData _hub({
  bool paperLive = true,
  bool paperCompleted = false,
  bool paperChecking = false,
  bool caShotsEnabled = true,
  int streak = 0,
}) {
  final paperDate =
      DailyCaSchedule.paperQuizContentDate() ?? DateTime(2026, 12, 25);
  return TodayHubData(
    warEnabled: false,
    warDateId: '2026-12-26',
    warDoc: null,
    warSubmitted: false,
    yesterdayWarDateId: '2026-12-25',
    yesterdayWarDoc: null,
    yesterdayWarSubmitted: false,
    caEnabled: true,
    caShotsEnabled: caShotsEnabled,
    paperDate: paperDate,
    paperLive: paperLive,
    paperChecking: paperChecking,
    paperCompleted: paperCompleted,
    paperResultsOpened: false,
    staticAvailable: true,
    staticSubject: 'polity',
    staticSubjectDisplay: 'Polity',
    staticCompleted: false,
    revisionWrongCount: 0,
    revisionBookmarkCount: 0,
    streak: streak,
    fullDaysThisWeek: 0,
  );
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late UserDatabase db;

  setUp(() {
    db = UserDatabase(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<List<String>> pumpHomeHero(
    WidgetTester tester, {
    required double screenWidth,
    Locale locale = const Locale('en'),
    double textScale = 1,
    TodayHubData? hub,
    bool pyqDone = false,
    Widget? child,
  }) async {
    tester.view.physicalSize = Size(screenWidth, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final errors = <String>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details.exceptionAsString());
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userDatabaseProvider.overrideWithValue(db),
          analyticsServiceProvider.overrideWithValue(
            AnalyticsService(const [], skipCapture: () => true),
          ),
          todayHubProvider.overrideWithValue(hub ?? _hub()),
          homePyqHeroDoneProvider.overrideWith((ref) async => pyqDone),
          dailyCaCalendarMinDateProvider.overrideWith(
            (ref) async => DailyCaSchedule.defaultCalendarMinDate,
          ),
          dailyCaDayCompletedProvider.overrideWith((ref, iso) async => false),
          dailyCaLatestAttemptProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, appChild) {
            return MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: appChild!,
            );
          },
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              children: [child ?? const HomeHeroPager()],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    FlutterError.onError = previous;
    return errors;
  }

  testWidgets('prints Daily CA card natural size on a 360-wide phone', (
    tester,
  ) async {
    await pumpHomeHero(
      tester,
      screenWidth: 360,
      pyqDone: true,
      child: const DailyCaHomeCard(),
    );
    final size = tester.getSize(find.byType(DailyCaHomeCard));
    // ignore: avoid_print
    print('full-width natural DailyCaHomeCard size=$size');
    // ignore: avoid_print
    print('live title visible=${find.text("Today's Current Affairs test is live").evaluate().isNotEmpty}');
    // ignore: avoid_print
    print('preparing title visible=${find.text("Today's Current Affairs test is on its way").evaluate().isNotEmpty}');
    // ignore: avoid_print
    print('closed title visible=${find.text('Next test opens at 6 AM').evaluate().isNotEmpty}');
    expect(size.width, greaterThan(0));
  });

  testWidgets('prints pager card size on a 360-wide phone', (tester) async {
    await pumpHomeHero(tester, screenWidth: 360);
    final cards = find.byType(DailyCaHomeCard);
    // ignore: avoid_print
    print('pager DailyCaHomeCard count=${cards.evaluate().length} size=${tester.getSize(cards.first)}');
    final pager = tester.getSize(find.byType(PageView));
    // ignore: avoid_print
    print('PageView size=$pager');
  });

  testWidgets('preparing card natural size', (tester) async {
    await pumpHomeHero(
      tester,
      screenWidth: 360,
      pyqDone: true,
      hub: _hub(paperLive: false, paperChecking: true),
      child: const DailyCaHomeCard(),
    );
    final size = tester.getSize(find.byType(DailyCaHomeCard));
    // ignore: avoid_print
    print('preparing DailyCaHomeCard size=$size');
  });

  testWidgets('home hero pager does not overflow on common phones', (
    tester,
  ) async {
    const cases = <(double, Locale, double)>[
      (320, Locale('en'), 1),
      (360, Locale('en'), 1),
      (360, Locale('hi'), 1),
      (360, Locale('en'), 1.3),
      (390, Locale('en'), 1),
      (412, Locale('hi'), 1.15),
    ];

    for (final (width, locale, scale) in cases) {
      final errors = await pumpHomeHero(
        tester,
        screenWidth: width,
        locale: locale,
        textScale: scale,
      );
      expect(
        errors.where((e) => e.contains('overflowed')),
        isEmpty,
        reason:
            'width=$width locale=${locale.languageCode} scale=$scale errors=$errors',
      );
    }
  });
}
