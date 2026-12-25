import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:upsc_wars/features/results/domain/session_insight_case.dart';
import 'package:upsc_wars/features/results/widgets/questions_to_review_card.dart';
import 'package:upsc_wars/features/results/widgets/session_summary_compact.dart';
import 'package:upsc_wars/l10n/app_localizations.dart';

void main() {
  testWidgets('score card fills a landscape tablet column', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1180, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 520,
            height: 560,
            child: SessionScoreSummaryCard(
              correct: 4,
              wrong: 6,
              skipped: 0,
              total: 10,
              netScore: 4.04,
              fillHeight: true,
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('4.04'), findsOneWidget);
    final card = tester.getSize(find.byType(SessionScoreSummaryCard));
    expect(card.height, 560);
  });

  testWidgets('review card fills a landscape tablet column', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1180, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: 520,
              height: 560,
              child: QuestionsToReviewCard(
                sessionId: 's1',
                insightCase: SessionInsightCase.a,
                sureWrong: 5,
                eduWrong: 1,
                subject: 'Economy',
                weakestTopic: 'Fiscal Policy',
                fillHeight: true,
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Review your mistakes'), findsOneWidget);
    final card = tester.getSize(find.byType(QuestionsToReviewCard));
    expect(card.height, 560);
  });
}
