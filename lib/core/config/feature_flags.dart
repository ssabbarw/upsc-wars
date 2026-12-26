abstract final class FeatureFlags {
  /// Enables the Community shell route and tab. Remote Config boolean
  /// `community_tab_enabled` can hide the tab when this is `true`.
  static const communityTab = bool.fromEnvironment(
    'ENABLE_COMMUNITY_TAB',
    defaultValue: true,
  );

  /// Paid test series entry points. Off until the practice bank is the
  /// default way to study. Pass `--dart-define=ENABLE_TEST_SERIES=true` to
  /// show it again.
  static const testSeries = bool.fromEnvironment(
    'ENABLE_TEST_SERIES',
    defaultValue: false,
  );

  /// Internal question editor (search, edit, publish corrections).
  static const questionEditor = bool.fromEnvironment(
    'ENABLE_QUESTION_EDITOR',
    defaultValue: false,
  );

  /// Community QOTD tab, feed, and explanation route. Off by default;
  /// QOTD screens and repository code stay in the tree. Pass
  /// `--dart-define=ENABLE_QOTD=true` to show the tab again.
  static const qotd = bool.fromEnvironment('ENABLE_QOTD', defaultValue: false);

  /// User-facing QOTD posting (Create flow + in-test Post QOTD). Off by
  /// default; posting screens and repository code stay in the tree. Pass
  /// `--dart-define=ENABLE_QOTD_POSTING=true` to show it again. Also
  /// requires [qotd].
  static const qotdPosting = bool.fromEnvironment(
    'ENABLE_QOTD_POSTING',
    defaultValue: false,
  );
}
