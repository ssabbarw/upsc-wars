import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:upsc_wars/core/analytics/analytics_service.dart';
import 'package:upsc_wars/core/providers/analytics_provider.dart';
import 'package:upsc_wars/core/providers/super_user_provider.dart';
import 'package:upsc_wars/features/fomo_pulse/domain/fomo_pulse_models.dart';
import 'package:upsc_wars/features/fomo_pulse/providers/fomo_pulse_providers.dart';
import 'package:upsc_wars/features/fomo_pulse/screens/fomo_pulse_history_screen.dart';
import 'package:upsc_wars/l10n/l10n.dart';
import 'package:upsc_wars/shared/widgets/en_hi_language_toggle.dart';

class _FakeHistoryNotifier extends FomoPulseHistoryNotifier {
  _FakeHistoryNotifier(this._data);

  final FomoPulseHistoryData _data;

  @override
  Future<FomoPulseHistoryData> build() async => _data;
}

FomoPulse _pulse(String id, DateTime sentAt, {String? headline, int attempts = 4}) {
  return FomoPulse(
    pulseId: id,
    title: 'Title $id',
    body: 'Body $id',
    headline: headline ?? 'ISL to be Counted as a Mother Tongue in Census 2027 ($id)',
    newsSummary:
        'The Government of India has announced that the 2027 Census will document Indian Sign Language (ISL) as a distinct mother tongue, a step toward formally recognising India\'s deaf community.',
    sourceUrl: 'https://example.com/$id',
    question: FomoPulseQuestion.fromMap(null),
    sentAt: sentAt,
    expiresAt: sentAt.add(const Duration(days: 2)),
    attemptCount: attempts,
    correctCount: attempts > 0 ? 3 : 0,
  );
}

Widget _wrap(FomoPulseHistoryData data) {
  return ProviderScope(
    overrides: [
      analyticsServiceProvider.overrideWithValue(AnalyticsService(const [])),
      isSuperUserProvider.overrideWithValue(false),
      fomoPulseHistoryProvider.overrideWith(() => _FakeHistoryNotifier(data)),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const FomoPulseHistoryScreen(),
    ),
  );
}

void main() {
  final sample = (
    pulses: [
      _pulse('p1', DateTime(2026, 12, 27, 22, 16)),
      _pulse('p2', DateTime(2026, 12, 10, 22, 7), attempts: 12),
      _pulse('p3', DateTime(2026, 12, 1, 9, 7), headline: 'Short title'),
      _pulse('p4', DateTime(2026, 11, 20, 14, 0), attempts: 0),
    ],
    attempts: {
      'p3': FomoPulseAttemptState(
        attempted: true,
        selectedOption: 'A',
        isCorrect: true,
      ),
    },
    hasMore: false,
  );

  testWidgets('landscape tablet uses month-grouped editorial grid', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(sample));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);
    // Language toggle lives inside the AppBar on landscape tablets.
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(EnHiLanguageToggle),
      ),
      findsOneWidget,
    );
  });

  testWidgets('compact landscape tablet lays out without overflow', (tester) async {
    tester.view.physicalSize = const Size(960, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(sample));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('December 2026'), findsOneWidget);
  });

  testWidgets('phone portrait keeps day-grouped list layout', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(sample));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Sun, 27 Dec'), findsOneWidget);
    expect(find.text('Thu, 10 Dec'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(EnHiLanguageToggle),
      ),
      findsNothing,
    );
  });
}
