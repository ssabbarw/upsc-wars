import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/features/daily_ca/widgets/daily_ca_podium_medal.dart';

void main() {
  test('a narrow column shrinks the mark and a wide one keeps the cap', () {
    expect(DailyCaPodiumMedal.widthForColumn(columnWidth: 40, cap: 56), 36);
    expect(DailyCaPodiumMedal.widthForColumn(columnWidth: 200, cap: 56), 56);
  });

  testWidgets('places 1 to 3 use the champion, silver, and bronze art', (
    tester,
  ) async {
    const expected = <int, String>{
      1: 'rank-1-champion.png',
      2: 'rank-2-silver.png',
      3: 'rank-3-bronze.png',
    };
    for (final place in expected.keys) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DailyCaPodiumMedal(place: place, width: 48)),
        ),
      );
      final image = tester.widget<Image>(find.byType(Image));
      final provider = image.image;
      expect(provider, isA<AssetImage>());
      expect((provider as AssetImage).assetName, endsWith(expected[place]!));
    }
  });
}
