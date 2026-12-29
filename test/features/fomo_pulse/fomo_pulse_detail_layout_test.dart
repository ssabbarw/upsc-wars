import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:upsc_wars/core/analytics/analytics_service.dart';
import 'package:upsc_wars/core/providers/analytics_provider.dart';
import 'package:upsc_wars/features/fomo_pulse/domain/fomo_pulse_models.dart';
import 'package:upsc_wars/features/fomo_pulse/providers/fomo_pulse_providers.dart';
import 'package:upsc_wars/features/fomo_pulse/screens/fomo_pulse_detail_screen.dart';
import 'package:upsc_wars/features/fomo_pulse/widgets/fomo_pulse_mcq_panel.dart';
import 'package:upsc_wars/l10n/l10n.dart';

class _FakeDetailNotifier extends FomoPulseDetailNotifier {
  _FakeDetailNotifier(super.pulseId, this._data);

  final FomoPulseDetailData _data;

  @override
  Future<FomoPulseDetailData> build() async => _data;
}

FomoPulse _samplePulse() {
  return FomoPulse(
    pulseId: 'p1',
    title: 'Push title',
    body: 'Push body',
    headline: 'ISL to be Counted as a Mother Tongue in Census 2027',
    newsSummary:
        'The Government of India has announced that the 2027 Census will document Indian Sign Language (ISL) as a distinct mother tongue, a step toward formally recognising India\'s deaf community in official data. Academic estimates put ISL users at about 60 lakh.',
    upscPoints: const [
      'Rights of Persons with Disabilities Act, 2016 context',
      'Census methodology and mother tongue classification',
    ],
    sourceUrl: 'https://example.com/isl',
    question: const FomoPulseQuestion(
      displayText: 'Which of the following statements about Indian Sign Language is correct?',
      optionA: 'Option A statement',
      optionB: 'Option B statement',
      optionC: 'Option C statement',
      optionD: 'Option D statement',
      correctOption: 'b',
      finalExplanation: 'Detailed explanation goes here.',
      gsSubject: 'Polity',
      topic: 'Social Justice',
      newsTrigger: 'Census 2027',
      questionType: 'statement-based',
    ),
    sentAt: DateTime(2026, 12, 27, 22, 16),
    expiresAt: DateTime(2026, 12, 29, 22, 16),
    attemptCount: 4,
    correctCount: 3,
  );
}

Widget _wrap(FomoPulseDetailData data) {
  final router = GoRouter(
    initialLocation: '/ca-shot/p1',
    routes: [
      GoRoute(
        path: '/ca-shot/p1',
        builder: (context, state) => const FomoPulseDetailScreen(pulseId: 'p1'),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      analyticsServiceProvider.overrideWithValue(AnalyticsService(const [])),
      fomoPulseDetailProvider.overrideWith2(
        (id) => _FakeDetailNotifier(id, data),
      ),
    ],
    child: MaterialApp.router(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ),
  );
}

void main() {
  final sample = (pulse: _samplePulse(), attempt: null);

  testWidgets('landscape tablet shows news and MCQ side by side without tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(sample));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(FomoPulseMcqPanel), findsOneWidget);
    expect(
      find.text('ISL to be Counted as a Mother Tongue in Census 2027'),
      findsOneWidget,
    );
    expect(find.text('Read more'), findsNothing);
    expect(
      find.text('• Rights of Persons with Disabilities Act, 2016 context'),
      findsOneWidget,
    );
  });

  testWidgets('compact landscape tablet lays out without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(sample));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(FomoPulseMcqPanel), findsOneWidget);
  });

  testWidgets('phone portrait keeps News / MCQ tabs', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(sample));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.text('News'), findsOneWidget);
    expect(find.text('MCQ'), findsOneWidget);
  });
}
