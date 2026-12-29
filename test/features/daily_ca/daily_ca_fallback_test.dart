import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/features/daily_ca/data/daily_ca_repository.dart';

void main() {
  group('DailyCaRepository.snapshotIsFallback', () {
    test('returns true when metadata.fallback is true', () {
      expect(
        DailyCaRepository.snapshotIsFallback({
          'metadata': {'fallback': true},
          'questions': [
            {
              'meta': {'source_name': 'InsightsIAS'},
            },
          ],
        }),
        isTrue,
      );
    });

    test('returns true when top-level fallback is true', () {
      expect(
        DailyCaRepository.snapshotIsFallback({
          'fallback': true,
          'questions': const [],
        }),
        isTrue,
      );
    });

    test('returns true when every question has meta.fallback true', () {
      expect(
        DailyCaRepository.snapshotIsFallback({
          'metadata': {'date': '2026-12-27'},
          'questions': [
            {
              'meta': {'fallback': true},
            },
            {
              'meta': {'fallback': true},
            },
          ],
        }),
        isTrue,
      );
    });

    test('returns false for a regular news paper', () {
      expect(
        DailyCaRepository.snapshotIsFallback({
          'metadata': {'date': '2026-12-28'},
          'questions': [
            {
              'meta': {'source_name': 'InsightsIAS'},
            },
            {
              'meta': {'fallback': true},
            },
          ],
        }),
        isFalse,
      );
    });
  });
}
