import '../../l10n/l10n.dart';

/// Where the notification-permission sheet is being considered.
enum NotificationPromptSurface { dailyWar, dailyCa, community, generic }

/// Automatic = capped/cooldown strategy. Explicit = user tapped a notify CTA.
enum NotificationPromptKind { automatic, explicit }

/// Copy for the pre-permission sheet. Hero is contextual; [alsoLine] names
/// the other notification uses so one prompt covers the whole product.
class NotificationPromptCopy {
  const NotificationPromptCopy({
    required this.title,
    required this.body,
    required this.alsoLine,
    required this.cta,
    this.bullets = const [],
  });

  final String title;
  final String body;
  final String alsoLine;
  final String cta;
  final List<String> bullets;

  static NotificationPromptCopy forSurface(
    NotificationPromptSurface surface, [
    AppLocalizations? l10n,
    bool dailyWarEnabled = false,
  ]) {
    final strings = l10n ?? appL10n;
    return switch (surface) {
      NotificationPromptSurface.dailyWar => const NotificationPromptCopy(
        title: 'Get pinged before tonight’s Daily Battle',
        body:
            'One reminder, 30 minutes before the 9 PM Daily Battle — so you’re never scrambling in when it starts.',
        alsoLine:
            'You’ll also get Daily CA, Daily Drill, and community invites.',
        cta: 'Turn on reminders',
      ),
      NotificationPromptSurface.dailyCa => NotificationPromptCopy(
        title: strings.pushAskCaTitle,
        body: '',
        alsoLine: strings.pushAskAlso,
        bullets: [
          strings.pushAskBattleChat,
          strings.pushAskOpenChallenge,
          if (dailyWarEnabled)
            strings.pushAskDailyBattle
          else
            strings.pushAskDailyDrill,
        ],
        cta: strings.pushAskCta,
      ),
      NotificationPromptSurface.community => const NotificationPromptCopy(
        title: 'Get pinged for battles and replies',
        body:
            'Know when someone challenges you or replies in chat, without checking Community.',
        alsoLine: 'You’ll also get Daily Drill, current affairs, and CA Shots.',
        cta: 'Turn on alerts',
      ),
      NotificationPromptSurface.generic => const NotificationPromptCopy(
        title: 'Stay on track with useful pings',
        body:
            'Daily Drill, current affairs, CA Shots, and community invites — only the ones that help you show up.',
        alsoLine: 'You can turn these off anytime.',
        cta: 'Turn on reminders',
      ),
    };
  }
}

/// Timing helpers for the education sheet / post-onboarding settle delay.
abstract final class NotificationPromptPolicy {
  static const maxAutomaticShows = 2;
  static const automaticCooldown = Duration(hours: 24);
  static const screenSettleDelay = Duration(milliseconds: 800);

  /// Ask after the user has opened this many distinct explanations.
  static const explanationsBeforeAsk = 3;

  /// Automatic education sheets wait until the first-run demo is submitted.
  /// [firstTestDone] keeps existing users who already finished a test eligible.
  static bool canOfferAutomaticAsk({
    required bool demoSubmitted,
    bool firstTestDone = false,
  }) => demoSubmitted || firstTestDone;

  /// Let the explanation land before the permission sheet.
  static const explanationSettleDelay = Duration(milliseconds: 900);

  /// Frequency gate for automatic education-sheet shows.
  static bool shouldShowAutomatic({
    required int automaticShownCount,
    required DateTime? lastAutomaticShownAt,
    required DateTime now,
  }) {
    if (automaticShownCount >= maxAutomaticShows) return false;
    final last = lastAutomaticShownAt;
    if (last != null && now.difference(last) < automaticCooldown) {
      return false;
    }
    return true;
  }

  /// Sheet shows already offered on this install, including older one-shot flags.
  static int campaignShownCount({
    required int storedCount,
    required bool explanationAskShown,
    required bool returnVisitAskShown,
  }) {
    if (storedCount > 0) return storedCount;
    if (explanationAskShown || returnVisitAskShown) return 1;
    return 0;
  }

  /// First sheet is the third explanation, or a later-day Home fallback.
  /// The second sheet waits until a later calendar day after **Not now**.
  static bool shouldOfferHomeCampaignSheet({
    required int shownCount,
    required String? lastShownDay,
    required String today,
    required String? firstHomeDay,
  }) {
    if (shownCount >= maxAutomaticShows) return false;
    if (shownCount <= 0) {
      return firstHomeDay != null && firstHomeDay != today;
    }
    if (lastShownDay == null || lastShownDay == today) return false;
    return true;
  }

  /// Quiet reminder after a real OS deny, or after both sheet tries.
  static bool shouldShowPermissionReminder({
    required bool notificationsEnabled,
    required bool osDenied,
    required int campaignShownCount,
  }) {
    if (notificationsEnabled) return false;
    if (osDenied) return true;
    return campaignShownCount >= maxAutomaticShows;
  }
}
