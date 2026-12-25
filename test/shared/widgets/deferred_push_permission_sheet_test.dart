import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:upsc_wars/core/analytics/analytics_service.dart';
import 'package:upsc_wars/core/notifications/notification_prompt_policy.dart';
import 'package:upsc_wars/core/providers/analytics_provider.dart';
import 'package:upsc_wars/core/providers/kill_switch_provider.dart';
import 'package:upsc_wars/l10n/app_localizations.dart';
import 'package:upsc_wars/shared/widgets/deferred_push_permission_sheet.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> openSheet(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsServiceProvider.overrideWithValue(
            AnalyticsService(const [], skipCapture: () => true),
          ),
          dailyWarRemoteEnabledProvider.overrideWith((ref) async => false),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDeferredPushPermissionSheet(
                  context,
                  source: 'test',
                  surface: NotificationPromptSurface.dailyCa,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('first-test permission sheet stays short and specific', (
    tester,
  ) async {
    await openSheet(tester);

    expect(
      find.text("Don't miss tomorrow's Current Affairs test"),
      findsOneWidget,
    );
    expect(find.text("Also don't miss"), findsOneWidget);
    expect(find.text('Battle and chat invites'), findsOneWidget);
    expect(find.text('Open Challenge updates'), findsOneWidget);
    expect(find.text('Daily Drill reminder'), findsOneWidget);
    expect(find.text('Daily Battle at 9 PM'), findsNothing);
    expect(find.text('Tips to improve your score'), findsNothing);
    expect(find.text('Allow notifications'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    expect(find.textContaining('Get pinged'), findsNothing);
    expect(find.textContaining('CA Shots'), findsNothing);

    await tester.tapAt(const Offset(12, 12));
    await tester.pumpAndSettle();
    expect(
      find.text("Don't miss tomorrow's Current Affairs test"),
      findsOneWidget,
    );

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(
      find.text("Don't miss tomorrow's Current Affairs test"),
      findsNothing,
    );
  });

  testWidgets('Hindi first-test permission sheet uses localized copy', (
    tester,
  ) async {
    await openSheet(tester, locale: const Locale('hi'));

    expect(find.text('कल का Current Affairs test miss न करें'), findsOneWidget);
    expect(find.text('ये भी miss न करें'), findsOneWidget);
    expect(find.text('Battle और chat invites'), findsOneWidget);
    expect(find.text('Notifications allow करें'), findsOneWidget);
    expect(find.text('अभी नहीं'), findsOneWidget);
  });
}
