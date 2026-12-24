import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/core/review/app_review_policy.dart';

void main() {
  group('AppReviewPolicy.isEligible', () {
    final now = DateTime(2026, 12, 24, 12);

    test('blocks users with fewer than minCompletedSessions', () {
      expect(
        AppReviewPolicy.isEligible(
          completedSessions: AppReviewPolicy.minCompletedSessions - 1,
          promptCount: 0,
          lastPromptedAt: null,
          now: now,
        ),
        isFalse,
      );
    });

    test('allows engaged users who have never been prompted', () {
      expect(
        AppReviewPolicy.isEligible(
          completedSessions: AppReviewPolicy.minCompletedSessions,
          promptCount: 0,
          lastPromptedAt: null,
          now: now,
        ),
        isTrue,
      );
    });

    test('blocks during cooldown window', () {
      final recent = now.subtract(
        AppReviewPolicy.cooldown - const Duration(hours: 1),
      );
      expect(
        AppReviewPolicy.isEligible(
          completedSessions: 10,
          promptCount: 1,
          lastPromptedAt: recent,
          now: now,
        ),
        isFalse,
      );
    });

    test('allows again once cooldown has elapsed', () {
      final old = now.subtract(AppReviewPolicy.cooldown);
      expect(
        AppReviewPolicy.isEligible(
          completedSessions: 10,
          promptCount: 1,
          lastPromptedAt: old,
          now: now,
        ),
        isTrue,
      );
    });

    test('blocks once maxPrompts is reached', () {
      final veryOld = now.subtract(const Duration(days: 365));
      expect(
        AppReviewPolicy.isEligible(
          completedSessions: 50,
          promptCount: AppReviewPolicy.maxPrompts,
          lastPromptedAt: veryOld,
          now: now,
        ),
        isFalse,
      );
    });
  });
}
