/// High-delight moments where we may request a native OS in-app review.
enum AppReviewTrigger {
  /// User finished a practice/subject/topic test with a strong accuracy score.
  testResultsGoodScore,

  /// User completed a Daily Current Affairs paper.
  dailyCaCompleted,

  /// User won a head-to-head battle.
  battleWon,
}

/// Eligibility and cooldown rules for automatic native in-app review prompts.
///
/// Both Apple (SKStoreReviewController: max 3x per 365 days) and Google
/// (Play Core ReviewManager) enforce their own OS-level quotas; this policy
/// ensures we only ask engaged users at positive moments and never spam.
abstract final class AppReviewPolicy {
  /// User must have completed at least this many sessions before we ask.
  static const minCompletedSessions = 3;

  /// Minimum accuracy percentage (0–100) for [AppReviewTrigger.testResultsGoodScore].
  static const minGoodAccuracyPct = 60.0;

  /// Minimum time between automatic native review requests.
  static const cooldown = Duration(days: 30);

  /// Maximum number of automatic native review requests ever made by the app.
  static const maxPrompts = 3;

  /// Brief pause after landing on a results screen so the user sees their
  /// score/outcome before the OS review sheet appears.
  static const screenSettleDelay = Duration(milliseconds: 1200);

  /// Returns true when the user meets engagement, cap, and cooldown rules.
  static bool isEligible({
    required int completedSessions,
    required int promptCount,
    required DateTime? lastPromptedAt,
    required DateTime now,
  }) {
    if (completedSessions < minCompletedSessions) return false;
    if (promptCount >= maxPrompts) return false;
    if (lastPromptedAt != null && now.difference(lastPromptedAt) < cooldown) {
      return false;
    }
    return true;
  }
}
