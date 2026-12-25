import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/core/notifications/notification_prompt_policy.dart';
import 'package:upsc_wars/l10n/l10n.dart';

void main() {
  group('NotificationPromptPolicy.shouldShowAutomatic', () {
    final now = DateTime(2026, 8, 19, 17, 30);

    test('allows the first automatic show', () {
      expect(
        NotificationPromptPolicy.shouldShowAutomatic(
          automaticShownCount: 0,
          lastAutomaticShownAt: null,
          now: now,
        ),
        isTrue,
      );
    });

    test('blocks after max automatic shows', () {
      expect(
        NotificationPromptPolicy.shouldShowAutomatic(
          automaticShownCount: NotificationPromptPolicy.maxAutomaticShows,
          lastAutomaticShownAt: now.subtract(const Duration(days: 3)),
          now: now,
        ),
        isFalse,
      );
    });

    test('blocks during the 24h cooldown', () {
      expect(
        NotificationPromptPolicy.shouldShowAutomatic(
          automaticShownCount: 1,
          lastAutomaticShownAt: now.subtract(const Duration(hours: 6)),
          now: now,
        ),
        isFalse,
      );
    });

    test('asks after the third distinct explanation', () {
      expect(NotificationPromptPolicy.explanationsBeforeAsk, 3);
    });

    test('automatic asks wait until the demo test is submitted', () {
      expect(
        NotificationPromptPolicy.canOfferAutomaticAsk(demoSubmitted: false),
        isFalse,
      );
      expect(
        NotificationPromptPolicy.canOfferAutomaticAsk(demoSubmitted: true),
        isTrue,
      );
      expect(
        NotificationPromptPolicy.canOfferAutomaticAsk(
          demoSubmitted: false,
          firstTestDone: true,
        ),
        isTrue,
      );
    });

    test('allows a second show after cooldown', () {
      expect(
        NotificationPromptPolicy.shouldShowAutomatic(
          automaticShownCount: 1,
          lastAutomaticShownAt: now.subtract(const Duration(hours: 25)),
          now: now,
        ),
        isTrue,
      );
    });
  });

  group('NotificationPromptPolicy campaign follow-up', () {
    test('legacy one-shot flags count as the first sheet', () {
      expect(
        NotificationPromptPolicy.campaignShownCount(
          storedCount: 0,
          explanationAskShown: true,
          returnVisitAskShown: false,
        ),
        1,
      );
    });

    test('stored count wins once the new counter has been written', () {
      expect(
        NotificationPromptPolicy.campaignShownCount(
          storedCount: 1,
          explanationAskShown: true,
          returnVisitAskShown: true,
        ),
        1,
      );
    });

    test('Home waits until a later day for the first fallback ask', () {
      expect(
        NotificationPromptPolicy.shouldOfferHomeCampaignSheet(
          shownCount: 0,
          lastShownDay: null,
          today: '2026-12-25',
          firstHomeDay: '2026-12-25',
        ),
        isFalse,
      );
      expect(
        NotificationPromptPolicy.shouldOfferHomeCampaignSheet(
          shownCount: 0,
          lastShownDay: null,
          today: '2026-12-26',
          firstHomeDay: '2026-12-25',
        ),
        isTrue,
      );
    });

    test('second sheet waits until the next calendar day after Not now', () {
      expect(
        NotificationPromptPolicy.shouldOfferHomeCampaignSheet(
          shownCount: 1,
          lastShownDay: '2026-12-25',
          today: '2026-12-25',
          firstHomeDay: '2026-12-25',
        ),
        isFalse,
      );
      expect(
        NotificationPromptPolicy.shouldOfferHomeCampaignSheet(
          shownCount: 1,
          lastShownDay: '2026-12-25',
          today: '2026-12-26',
          firstHomeDay: '2026-12-25',
        ),
        isTrue,
      );
    });

    test('stops offering sheets after two tries', () {
      expect(
        NotificationPromptPolicy.shouldOfferHomeCampaignSheet(
          shownCount: 2,
          lastShownDay: '2026-12-26',
          today: '2026-12-28',
          firstHomeDay: '2026-12-25',
        ),
        isFalse,
      );
    });

    test('reminder appears after an OS deny or two sheet tries', () {
      expect(
        NotificationPromptPolicy.shouldShowPermissionReminder(
          notificationsEnabled: false,
          osDenied: true,
          campaignShownCount: 1,
        ),
        isTrue,
      );
      expect(
        NotificationPromptPolicy.shouldShowPermissionReminder(
          notificationsEnabled: false,
          osDenied: false,
          campaignShownCount: 1,
        ),
        isFalse,
      );
      expect(
        NotificationPromptPolicy.shouldShowPermissionReminder(
          notificationsEnabled: false,
          osDenied: false,
          campaignShownCount: 2,
        ),
        isTrue,
      );
    });
  });

  group('NotificationPromptCopy', () {
    test('war copy leads with Daily Battle and mentions other uses', () {
      final copy = NotificationPromptCopy.forSurface(
        NotificationPromptSurface.dailyWar,
      );
      expect(copy.title.toLowerCase(), contains('daily battle'));
      expect(copy.body.toLowerCase(), contains('daily battle'));
      expect(copy.alsoLine.toLowerCase(), contains('daily ca'));
      expect(copy.alsoLine.toLowerCase(), isNot(contains('static war')));
    });

    test('generic copy covers the main product pings', () {
      final copy = NotificationPromptCopy.forSurface(
        NotificationPromptSurface.generic,
      );
      expect(copy.body.toLowerCase(), contains('daily drill'));
      expect(copy.cta.toLowerCase(), contains('reminders'));
    });

    test('first-test copy leads with tomorrow’s CA and a short also-list', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final copy = NotificationPromptCopy.forSurface(
        NotificationPromptSurface.dailyCa,
        l10n,
      );
      expect(copy.title, l10n.pushAskCaTitle);
      expect(copy.body, isEmpty);
      expect(copy.alsoLine, l10n.pushAskAlso);
      expect(copy.bullets, [
        l10n.pushAskBattleChat,
        l10n.pushAskOpenChallenge,
        l10n.pushAskDailyDrill,
      ]);
      expect(copy.cta, l10n.pushAskCta);
    });

    test('first-test copy mentions Daily Battle only when that event is on', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final copy = NotificationPromptCopy.forSurface(
        NotificationPromptSurface.dailyCa,
        l10n,
        true,
      );
      expect(copy.bullets, [
        l10n.pushAskBattleChat,
        l10n.pushAskOpenChallenge,
        l10n.pushAskDailyBattle,
      ]);
      expect(copy.bullets, isNot(contains(l10n.pushAskDailyDrill)));
    });
  });
}
