import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:upsc_wars/core/admin_dashboard/admin_dashboard_service.dart';
import 'package:upsc_wars/core/admin_dashboard/pending_notification_conversion.dart';
import 'package:upsc_wars/core/analytics/activation_milestones.dart';
import 'package:upsc_wars/core/analytics/analytics_events.dart';
import 'package:upsc_wars/core/analytics/analytics_global_dispatch.dart';
import 'package:upsc_wars/core/analytics/session_entry_source.dart';
import 'package:upsc_wars/core/debug/cursor_debug_log.dart';
import 'package:upsc_wars/core/debug/upsc_wars_trace.dart';
import 'package:upsc_wars/core/notifications/notification_open_stack.dart';
import 'package:upsc_wars/core/notifications/notification_prompt_policy.dart';
import 'package:upsc_wars/core/providers/kill_switch_provider.dart';
import 'package:upsc_wars/core/providers/prefs_provider.dart';
import 'package:upsc_wars/core/router/app_router.dart';
import 'package:upsc_wars/core/services/app_local_notifications_service.dart';
import 'package:upsc_wars/core/services/fcm_token_sync_service.dart';
import 'package:upsc_wars/features/community/open_challenge/open_challenge_fcm.dart';
import 'package:upsc_wars/features/chat/chat_fcm.dart';
import 'package:upsc_wars/features/chat/domain/entities/chat_thread_route_payload.dart';
import 'package:upsc_wars/features/daily_war/daily_war_constants.dart';
import 'package:upsc_wars/features/home/domain/today_hero.dart';
import 'package:upsc_wars/features/home/providers/today_hero_intent_provider.dart';
import 'package:upsc_wars/features/daily_ca/daily_ca_admin_constants.dart';
import 'package:upsc_wars/features/memory_pairs/push/push_memory_pairs_fcm.dart';
import 'package:upsc_wars/features/memory_pairs/push/push_memory_pairs_launch_params.dart';
import 'package:upsc_wars/features/mini_games/push/push_revision_game_fcm.dart';
import 'package:upsc_wars/features/mini_games/push/push_revision_game_launch_params.dart';
import 'package:upsc_wars/features/fomo_pulse/fomo_pulse_fcm.dart';
import 'package:upsc_wars/features/push_spot_test/push_spot_test_fcm.dart';
import 'package:upsc_wars/features/push_spot_test/push_spot_test_launch_params.dart';
import 'package:upsc_wars/features/notifications/long_html_notification_constants.dart';
import 'package:upsc_wars/shared/widgets/app_toast.dart';
import 'package:upsc_wars/shared/widgets/deferred_push_permission_sheet.dart';

/// FCM setup for battle invites, long HTML announcements, and deep links.
class BattleMessagingService {
  BattleMessagingService._();

  /// Set from [main] after [FirebaseMessaging.instance.getInitialMessage] so
  /// the launch intent is not lost before the router exists.
  static RemoteMessage? _pendingOpenedNotification;

  static GoRouter? _router;

  /// The [GoRouter] currently attached to the widget tree.
  ///
  /// [appRouterProvider] watches auth state, so it rebuilds and yields a new
  /// [GoRouter] whenever sign-in state changes. Navigating on a stale instance
  /// silently does nothing — it has no [Router] widget listening — so always
  /// resolve through the root navigator and only fall back to the instance
  /// captured at [initialize].
  static GoRouter? get _activeRouter {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx != null) {
      try {
        return GoRouter.of(ctx);
      } catch (_) {
        // No InheritedGoRouter above this context yet.
      }
    }
    return _router;
  }

  /// iOS throws `permissionRequestInProgress` if `requestPermission()` is called
  /// concurrently. Keep a single in-flight request and share it across callers.
  static Future<AuthorizationStatus?>? _pushPermissionRequestInFlight;

  /// One education sheet at a time (War / CA / Community can all settle).
  static Future<void>? _educationPromptInFlight;

  static void setPendingOpenedNotification(RemoteMessage message) {
    _pendingOpenedNotification = message;
  }

  static Future<void> initialize(GoRouter router) async {
    _router = router;
    upscWarsTrace('BattleMessagingService.initialize: router assigned');
    final messaging = FirebaseMessaging.instance;
    await messaging.setAutoInitEnabled(true);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      // iOS: required for banner/sound while the app is in foreground.
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    }
    // #region agent log
    unawaited(() async {
      try {
        final settings = await messaging.getNotificationSettings();
        final apns = await messaging.getAPNSToken();
        final fcm = await messaging.getToken();
        await CursorDebugLog.write(
          hypothesisId: 'A',
          location: 'battle_messaging_service.dart:initialize',
          message: 'Push bootstrap snapshot',
          data: {
            'platform': defaultTargetPlatform.toString(),
            'authStatus': settings.authorizationStatus.toString(),
            'apnsTokenPresent': apns != null && apns.trim().isNotEmpty,
            'fcmTokenPresent': fcm != null && fcm.trim().isNotEmpty,
          },
        );
      } catch (e) {
        debugPrint('BattleMessagingService.initialize: push snapshot failed: $e');
      }
    }());
    // #endregion

    if (!kIsWeb) {
      AppLocalNotificationsService.onBattleInviteLocalTap = (sessionId) {
        SessionEntrySource.capture(
          SessionEntrySource.push,
          detail: 'battle_join',
        );
        PendingNotificationConversion.captureFromLocalKind('battle_join');
        unawaited(
          _recordAdminNotificationOpen(
            notificationId: 'battle__$sessionId',
            kind: 'battle_join',
          ),
        );
        logGlobalAnalytics(
          const AppNotificationOpenEvent(channel: 'local', kind: 'battle_join'),
        );
        _openStack(NotificationOpenStacks.battleJoin(sessionId));
      };
      AppLocalNotificationsService.onNoTestReminderTap = () {
        SessionEntrySource.capture(
          SessionEntrySource.push,
          detail: 'no_test_reminder',
        );
        PendingNotificationConversion.captureFromLocalKind('no_test_reminder');
        unawaited(
          _recordAdminNotificationOpen(
            notificationId: 'local__no_test_reminder',
            kind: 'no_test_reminder',
          ),
        );
        logGlobalAnalytics(
          const AppNotificationOpenEvent(
            channel: 'local',
            kind: 'no_test_reminder',
          ),
        );
        final r = _activeRouter;
        if (r == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          r.go('/');
        });
      };
      AppLocalNotificationsService.onDailyPracticeReminderTap = ({
        required bool openMissedQuestions,
      }) {
        SessionEntrySource.capture(
          SessionEntrySource.push,
          detail: 'daily_practice_reminder',
        );
        PendingNotificationConversion.captureFromLocalKind(
          'daily_practice_reminder',
        );
        unawaited(
          _recordAdminNotificationOpen(
            notificationId: 'local__daily_practice_reminder',
            kind: 'daily_practice_reminder',
          ),
        );
        logGlobalAnalytics(
          const AppNotificationOpenEvent(
            channel: 'local',
            kind: 'daily_practice_reminder',
          ),
        );
        final r = _activeRouter;
        if (r == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (openMissedQuestions) {
            r.go('/revision-queue');
            return;
          }
          TodayHeroIntentStore.capture(TodaySlotId.practice);
          r.go(TodayHero.homeLocation(hero: TodaySlotId.practice));
        });
      };
      AppLocalNotificationsService.onFomoPulseLocalTap = (pulseId) {
        SessionEntrySource.capture(
          SessionEntrySource.push,
          detail: FomoPulseFcm.kind,
        );
        PendingNotificationConversion.captureFromLocalKind(FomoPulseFcm.kind);
        logGlobalAnalytics(
          const AppNotificationOpenEvent(channel: 'local', kind: 'fomo_pulse'),
        );
        logGlobalAnalytics(
          CaShotNotifOpenedEvent(pulseId: pulseId, channel: 'local'),
        );
        _navigateToPulse(pulseId);
      };
      AppLocalNotificationsService.consumePendingFomoPulseTap();
      AppLocalNotificationsService.onChatMessageLocalTap =
          ({required chatId, required senderEmail, required senderName}) {
            SessionEntrySource.capture(
              SessionEntrySource.push,
              detail: ChatFcm.kind,
            );
            logGlobalAnalytics(
              const AppNotificationOpenEvent(
                channel: 'local',
                kind: ChatFcm.kind,
              ),
            );
            _navigateToChat(
              chatId: chatId,
              peerEmail: senderEmail,
              peerName: senderName,
            );
          };
      AppLocalNotificationsService.consumePendingChatMessageTap();
      AppLocalNotificationsService.onDailyCaPaperReminderTap = () {
        SessionEntrySource.capture(
          SessionEntrySource.push,
          detail: 'daily_ca_paper_reminder',
        );
        PendingNotificationConversion.captureFromLocalKind(
          'daily_ca_paper_reminder',
        );
        unawaited(
          _recordAdminNotificationOpen(
            notificationId: 'local__daily_ca_paper_reminder',
            kind: 'daily_ca_paper_reminder',
          ),
        );
        logGlobalAnalytics(
          const AppNotificationOpenEvent(
            channel: 'local',
            kind: 'daily_ca_paper_reminder',
          ),
        );
        final r = _activeRouter;
        if (r == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          TodayHeroIntentStore.capture(TodaySlotId.current);
          r.go(TodayHero.homeLocation(hero: TodaySlotId.current));
        });
      };
      await AppLocalNotificationsService.ensureInitialized();
      await AppLocalNotificationsService.dispatchLaunchNotificationIfNeeded();
    }

    FcmTokenSyncService.ensureTokenRefreshSubscription();
    // Guests never hit the signed-in auth listener; subscribe broadcast topics here.
    unawaited(FcmTokenSyncService.syncForCurrentUser());

    // Foreground: system tray often does not show; surface payload in-app.
    FirebaseMessaging.onMessage.listen(_onForegroundMessage);

    FirebaseMessaging.onMessageOpenedApp.listen(_handleDataMessage);

    final initial =
        _pendingOpenedNotification ?? await messaging.getInitialMessage();
    _pendingOpenedNotification = null;
    upscWarsTrace(
      'BattleMessagingService.initialize: initialMessage='
      '${initial == null ? 'null' : initial.data.toString()}',
    );
    if (initial != null) {
      _scheduleNavigateFromOpenedNotification(router, initial, channel: 'fcm');
    }

    // A local-notification tap can land before the router was assigned.
    _consumePendingPulseNavigation();
    _consumePendingChatNavigation();
    upscWarsTrace('BattleMessagingService.initialize: done');
  }

  static void _onForegroundMessage(RemoteMessage message) {
    final n = message.notification;
    final title = n?.title?.trim();
    final bodyRaw = n?.body?.trim();
    final resolvedTitle = (title != null && title.isNotEmpty)
        ? title
        : 'Message';
    final resolvedBody = (bodyRaw != null && bodyRaw.isNotEmpty)
        ? bodyRaw
        : (message.data.isEmpty ? 'New notification' : message.data.toString());

    final rawSessionId = message.data['sessionId'];
    final sessionId = rawSessionId == null
        ? null
        : rawSessionId.toString().trim().isEmpty
        ? null
        : rawSessionId.toString().trim();
    final kind = message.data['kind']?.toString().trim().toLowerCase();
    if (!_fcmKindEnabled(kind)) return;
    final isSelfTest = kind == 'self_test';
    final isBattleJoinInvite =
        !kIsWeb &&
        !isSelfTest &&
        !messageOpensLongHtmlScreen(message) &&
        sessionId != null &&
        sessionId.isNotEmpty;
    final isChatMessage = kind == ChatFcm.kind;

    if (isBattleJoinInvite) {
      unawaited(
        AppLocalNotificationsService.showForegroundBattleInvite(
          title: resolvedTitle == 'Message' ? 'Battle invite' : resolvedTitle,
          body: resolvedBody == 'New notification'
              ? 'Tap to join this battle'
              : resolvedBody,
          sessionId: sessionId,
        ),
      );
      return;
    }
    if (isChatMessage) {
      final chatId = ChatFcm.chatIdFromData(message.data);
      final senderEmail = ChatFcm.senderEmailFromData(message.data);
      if (chatId == null || senderEmail == null) return;
      if (_isOnChatThread(chatId)) return;
      // iOS already presents the FCM banner in the foreground.
      if (_systemShowsForegroundFcmBanner) return;
      final senderName =
          ChatFcm.senderNameFromData(message.data) ??
          ((title != null && title.isNotEmpty) ? title : 'UPSC Warrior');
      unawaited(
        AppLocalNotificationsService.showForegroundChatMessage(
          title: senderName,
          body: (bodyRaw != null && bodyRaw.isNotEmpty)
              ? bodyRaw
              : 'Tap to open chat',
          chatId: chatId,
          senderEmail: senderEmail,
          senderName: senderName,
        ),
      );
      return;
    }

    // Fomo Pulse: on Android, FCM does not show a tray item while the app is
    // open, so post a local notification. iOS already shows the FCM banner via
    // [setForegroundNotificationPresentationOptions] — posting another local
    // one duplicates it.
    if (kind == FomoPulseFcm.kind) {
      final pulseId = FomoPulseFcm.pulseIdFromData(message.data);
      upscWarsTrace('FomoPulse foreground message pulseId=$pulseId');
      if (pulseId != null && pulseId.isNotEmpty) {
        if (!_systemShowsForegroundFcmBanner) {
          unawaited(
            AppLocalNotificationsService.showForegroundFomoPulse(
              title: resolvedTitle,
              body: resolvedBody,
              pulseId: pulseId,
            ),
          );
        }
        return;
      }
    }

    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    AppToast.showText(
      ctx,
      '$resolvedTitle\n$resolvedBody',
      duration: const Duration(seconds: 6),
    );
  }

  /// Pulse tap that arrived before [_router] was available (cold start).
  static String? _pendingPulseId;

  static ({String chatId, String peerEmail, String? peerName})? _pendingChatNav;

  /// iOS presents FCM `notification` payloads in the foreground because
  /// [FirebaseMessaging.setForegroundNotificationPresentationOptions] is on.
  /// Posting a second local notification would duplicate the banner.
  static bool get _systemShowsForegroundFcmBanner =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool _isOnChatThread(String chatId) {
    final path = _activeRouter?.routeInformationProvider.value.uri.path ?? '';
    return path == '/chat/${chatId.trim()}';
  }

  /// `go` [stack.base], then `push` overlays on the next frame so back walks
  /// the stack (leaf → hub → Home / Community).
  static void _openStack(NotificationOpenStack stack, {Object? extra}) {
    final r = _activeRouter;
    if (r == null) {
      upscWarsTrace('notification stack deferred base=${stack.base}');
      return;
    }
    upscWarsTrace(
      'notification stack go ${stack.base} then push ${stack.overlays}',
    );
    r.go(stack.base, extra: stack.overlays.isEmpty ? extra : null);
    if (stack.overlays.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final router = _activeRouter ?? r;
      for (var i = 0; i < stack.overlays.length; i++) {
        final last = i == stack.overlays.length - 1;
        router.push(stack.overlays[i], extra: last ? extra : null);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Navigate to a Fomo Pulse detail screen. Works whether called from a
  /// local notification tap (foreground) or an FCM background tap.
  static void _navigateToPulse(String pulseId) {
    final r = _activeRouter;
    if (r == null) {
      upscWarsTrace('FomoPulse nav deferred: router not ready id=$pulseId');
      _pendingPulseId = pulseId;
      return;
    }
    _openStack(NotificationOpenStacks.caShot(pulseId));
  }

  static void _navigateToChat({
    required String chatId,
    required String peerEmail,
    String? peerName,
  }) {
    if (_isOnChatThread(chatId)) return;
    final r = _activeRouter;
    if (r == null) {
      upscWarsTrace('Chat nav deferred: router not ready');
      _pendingChatNav = (
        chatId: chatId,
        peerEmail: peerEmail,
        peerName: peerName,
      );
      return;
    }
    final payload = ChatThreadRoutePayload(
      peerEmail: peerEmail,
      peerDisplayName: (peerName != null && peerName.trim().isNotEmpty)
          ? peerName.trim()
          : 'UPSC Warrior',
    );
    _openStack(
      NotificationOpenStacks.chat(
        chatId: chatId,
        peerEmail: peerEmail,
        peerName: payload.peerDisplayName,
      ),
      extra: payload,
    );
  }

  static void _consumePendingPulseNavigation() {
    final id = _pendingPulseId;
    if (id == null) return;
    _pendingPulseId = null;
    _navigateToPulse(id);
  }

  static void _consumePendingChatNavigation() {
    final pending = _pendingChatNav;
    if (pending == null) return;
    _pendingChatNav = null;
    _navigateToChat(
      chatId: pending.chatId,
      peerEmail: pending.peerEmail,
      peerName: pending.peerName,
    );
  }

  static void _handleDataMessage(RemoteMessage message) {
    final router = _activeRouter;
    upscWarsTrace(
      'onMessageOpenedApp data=${message.data} routerReady=${router != null}',
    );
    if (router == null) return;
    _scheduleNavigateFromOpenedNotification(router, message, channel: 'fcm');
  }

  static bool _featureRemoteEnabled(String key) {
    try {
      return FirebaseRemoteConfig.instance.getBool(key);
    } on Object {
      return true;
    }
  }

  static bool _fcmKindEnabled(String? kind) {
    if (kind == FomoPulseFcm.kind) {
      return _featureRemoteEnabled(caShotsEnabledRemoteConfigKey);
    }
    if (kind == DailyCaConstants.fcmKind) {
      return _featureRemoteEnabled(dailyCaEnabledRemoteConfigKey);
    }
    if (kind == DailyWarConstants.fcmKind) {
      return _featureRemoteEnabled(dailyWarEnabledRemoteConfigKey);
    }
    return true;
  }

  static String _notificationOpenKind(RemoteMessage message) {
    // CA Shot must win over long-html: legacy broadcasts set both so old
    // clients open the update page, while this build opens the shot.
    final raw = message.data['kind']?.toString().trim().toLowerCase();
    if (raw == FomoPulseFcm.kind) return FomoPulseFcm.kind;
    if (messageOpensLongHtmlScreen(message)) return 'long_html';
    if (raw == OpenChallengeFcm.kind) return 'open_challenge';
    if (raw == ChatFcm.kind) return ChatFcm.kind;
    if (raw == PushSpotTestFcm.kind) return PushSpotTestFcm.kind;
    if (raw == PushMemoryPairsFcm.kind) return PushMemoryPairsFcm.kind;
    if (raw == PushRevisionGameFcm.kind) return PushRevisionGameFcm.kind;
    if (raw == DailyCaConstants.fcmKind) return DailyCaConstants.fcmKind;
    if (raw == DailyWarConstants.fcmKind) return DailyWarConstants.fcmKind;
    if (raw == DailyCaAdminConstants.fcmKind) {
      return DailyCaAdminConstants.fcmKind;
    }
    final sid = message.data['sessionId']?.toString().trim() ?? '';
    if (sid.isNotEmpty) return 'battle_join';
    return raw != null && raw.isNotEmpty ? raw : 'unknown';
  }

  static void _logNotificationOpen(RemoteMessage message, String channel) {
    final kind = _notificationOpenKind(message);
    SessionEntrySource.capture(SessionEntrySource.push, detail: kind);
    PendingNotificationConversion.captureFromFcm(message);
    final notifId = PendingNotificationConversion.notificationIdFromData(
      message.data,
    );
    if (notifId != null) {
      unawaited(
        _recordAdminNotificationOpen(
          notificationId: notifId,
          kind: kind,
          title: message.notification?.title,
        ),
      );
    }
    logGlobalAnalytics(AppNotificationOpenEvent(channel: channel, kind: kind));
    if (kind == FomoPulseFcm.kind) {
      final pulseId = FomoPulseFcm.pulseIdFromData(message.data) ?? '';
      if (pulseId.isNotEmpty) {
        logGlobalAnalytics(
          CaShotNotifOpenedEvent(pulseId: pulseId, channel: channel),
        );
      }
    }
  }

  static Future<void> _recordAdminNotificationOpen({
    required String notificationId,
    required String kind,
    String? title,
  }) async {
    await AdminDashboardWriterService().recordNotificationOpen(
      notificationId: notificationId,
      kind: kind,
      title: title,
    );
  }

  /// Opens the long-HTML announcement screen when FCM **data** has
  /// [LongHtmlNotificationConstants.fcmDataKeyType] ==
  /// [LongHtmlNotificationConstants.fcmDataValueLongHtmlMessage] (case-insensitive).
  static bool messageOpensLongHtmlScreen(RemoteMessage message) {
    final raw = message.data[LongHtmlNotificationConstants.fcmDataKeyType];
    if (raw == null) return false;
    final s = raw.toString().trim().toLowerCase();
    return s == LongHtmlNotificationConstants.fcmDataValueLongHtmlMessage;
  }

  /// Routes after notification open (background / terminated).
  static void _scheduleNavigateFromOpenedNotification(
    GoRouter fallbackRouter,
    RemoteMessage message, {
    required String channel,
  }) {
    // Capture before post-frame navigation so cold-start `app_opened` can
    // attribute push before [SessionEntrySource.consume].
    SessionEntrySource.capture(
      SessionEntrySource.push,
      detail: _notificationOpenKind(message),
    );
    void go() {
      // Resolve at execution time: navigation is deferred a frame, and the
      // router instance can be replaced in between (see [_activeRouter]).
      final router = _activeRouter ?? fallbackRouter;
      if (kDebugMode) {
        debugPrint(
          'BattleMessagingService: notification opened, data=${message.data}',
        );
      }
      _logNotificationOpen(message, channel);
      final ocKind = message.data['kind']?.toString().trim().toLowerCase();
      if (!_fcmKindEnabled(ocKind)) {
        router.go('/');
        return;
      }
      if (ocKind == FomoPulseFcm.kind) {
        final pulseId = FomoPulseFcm.pulseIdFromData(message.data);
        if (pulseId != null && pulseId.isNotEmpty) {
          _navigateToPulse(pulseId);
          return;
        }
      }
      if (messageOpensLongHtmlScreen(message)) {
        _openStack(NotificationOpenStacks.longHtml);
        return;
      }
      if (ocKind == OpenChallengeFcm.kind) {
        final id = message.data[OpenChallengeFcm.challengeId]
            ?.toString()
            .trim();
        if (id != null && id.isNotEmpty) {
          _openStack(NotificationOpenStacks.openChallenge(id));
        }
        return;
      }
      if (ocKind == PushSpotTestFcm.kind) {
        final params = PushSpotTestLaunchParams(
          subject:
              message.data[PushSpotTestFcm.dataKeySubject]?.toString() ?? '',
          topic: message.data[PushSpotTestFcm.dataKeyTopic]?.toString() ?? '',
          subTopic: () {
            final subRaw =
                message.data[PushSpotTestFcm.dataKeySubtopic] ??
                message.data[PushSpotTestFcm.dataKeySubTopicAlt];
            final s = subRaw?.toString().trim();
            return s != null && s.isNotEmpty ? s : null;
          }(),
          questionUuid: PushSpotTestFcm.questionUuidFromData(message.data),
        );
        if (params.isValid) {
          final uri = Uri(
            path: '/spot-test/launch',
            queryParameters: params.toQueryParameters(),
          );
          _openStack(
            NotificationOpenStack(base: '/', overlays: [uri.toString()]),
          );
        }
        return;
      }
      if (ocKind == ChatFcm.kind) {
        final chatId = ChatFcm.chatIdFromData(message.data);
        final senderEmail = ChatFcm.senderEmailFromData(message.data);
        if (chatId != null && senderEmail != null) {
          _navigateToChat(
            chatId: chatId,
            peerEmail: senderEmail,
            peerName:
                ChatFcm.senderNameFromData(message.data) ??
                message.notification?.title,
          );
        }
        return;
      }
      if (ocKind == PushMemoryPairsFcm.kind) {
        final params = PushMemoryPairsLaunchParams.fromRemoteMessage(message);
        if (params.isValid) {
          _openStack(
            NotificationOpenStack(
              base: '/',
              overlays: [params.welcomeLocation],
            ),
          );
        }
        return;
      }
      if (ocKind == PushRevisionGameFcm.kind) {
        final params = PushRevisionGameLaunchParams.fromRemoteMessage(message);
        if (params.isValid) {
          router.go(params.hubLocation);
        }
        return;
      }
      if (ocKind == DailyWarConstants.fcmKind) {
        final phase = message.data['phase']?.toString();
        if (DailyWarConstants.fcmPhaseOpensHomeHero(phase)) {
          TodayHeroIntentStore.capture(TodaySlotId.war);
          router.go(TodayHero.homeLocation(hero: TodaySlotId.war));
        } else {
          _openStack(NotificationOpenStacks.dailyWarHub);
        }
        return;
      }
      if (ocKind == DailyCaConstants.fcmKind) {
        TodayHeroIntentStore.capture(TodaySlotId.current);
        router.go(TodayHero.homeLocation(hero: TodaySlotId.current));
        return;
      }
      if (ocKind == DailyCaAdminConstants.fcmKind) {
        final date = message.data['date']?.toString().trim() ?? '';
        if (date.isNotEmpty) {
          _openStack(NotificationOpenStacks.dailyCaReview(date));
        }
        return;
      }
      final sessionId = message.data['sessionId'] as String?;
      if (sessionId != null && sessionId.isNotEmpty) {
        _openStack(NotificationOpenStacks.battleJoin(sessionId));
      }
    }

    // Defer one frame so the shell route is committed before [push] (cold
    // start from notification tap).
    upscWarsTrace(
      'notificationOpen scheduling nav kind=${_notificationOpenKind(message)} '
      'channel=$channel',
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      upscWarsTrace('notificationOpen postFrame fired');
      go();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Current OS notification authorization (does not prompt).
  static Future<AuthorizationStatus> notificationAuthorizationStatus() async {
    if (kIsWeb) return AuthorizationStatus.authorized;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final sdkInt = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      if (sdkInt >= 33) {
        final enabled =
            await AppLocalNotificationsService.androidNotificationsEnabled();
        if (enabled == true) return AuthorizationStatus.authorized;
        if (enabled == false) return AuthorizationStatus.denied;
      }
    }
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return settings.authorizationStatus;
  }

  static bool notificationAuthorizationAllowsPush(AuthorizationStatus s) =>
      s == AuthorizationStatus.authorized ||
      s == AuthorizationStatus.provisional;

  static final Set<VoidCallback> _notificationPermissionChangeListeners = {};

  static void addNotificationPermissionChangeListener(VoidCallback listener) {
    _notificationPermissionChangeListeners.add(listener);
  }

  static void removeNotificationPermissionChangeListener(
    VoidCallback listener,
  ) {
    _notificationPermissionChangeListeners.remove(listener);
  }

  static void _notifyNotificationPermissionMayHaveChanged() {
    for (final listener in List<VoidCallback>.from(
      _notificationPermissionChangeListeners,
    )) {
      listener();
    }
  }

  /// Whether the user can receive notifications (or no runtime prompt is needed).
  static Future<bool> notificationsAreEnabled() async {
    if (kIsWeb) return true;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final sdkInt = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      if (sdkInt < 33) return true;
      return await AppLocalNotificationsService.androidNotificationsEnabled() ==
          true;
    }
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return notificationAuthorizationAllowsPush(settings.authorizationStatus);
  }

  /// Community/home banner: only when permission was explicitly denied.
  static Future<bool> shouldShowPushDeniedBanner() async {
    if (kIsWeb) return false;
    if (await notificationsAreEnabled()) return false;
    final status = await notificationAuthorizationStatus();
    return status == AuthorizationStatus.denied ||
        status == AuthorizationStatus.deniedPermanently;
  }

  /// Stable label for [AnalyticsEvent] payloads (not i18n).
  static String notificationAuthorizationStatusLabel(AuthorizationStatus s) {
    if (kIsWeb) return 'web_authorized';
    return switch (s) {
      AuthorizationStatus.authorized => 'authorized',
      AuthorizationStatus.denied => 'denied',
      AuthorizationStatus.deniedPermanently => 'denied_permanently',
      AuthorizationStatus.notDetermined => 'not_determined',
      AuthorizationStatus.provisional => 'provisional',
    };
  }

  static Future<void>? _returnVisitAsk;

  /// Home visit on a later calendar day than the first one, for people the
  /// post-first-test sheet never reached. Records the first day on day one.
  ///
  /// Whichever of this and [maybeAskPushAfterFirstFinishedQuiz] runs first
  /// wins; neither asks after a deny or once push is allowed.
  static Future<void> maybeAskPushOnReturnVisit() {
    final existing = _returnVisitAsk;
    if (existing != null) return existing;
    final future = _maybeAskPushOnReturnVisitBody();
    _returnVisitAsk = future;
    return future.whenComplete(() => _returnVisitAsk = null);
  }

  static Future<void> _maybeAskPushOnReturnVisitBody() async {
    try {
      if (kIsWeb) return;
      final prefs = PrefsService(await SharedPreferences.getInstance());
      final today = _localDayKey(DateTime.now());
      final firstDay = prefs.firstHomeVisitDay;
      if (firstDay == null) {
        prefs.firstHomeVisitDay = today;
        return;
      }
      if (firstDay == today) return;
      if (prefs.returnVisitPushAskShown || prefs.postFirstTestPushAskShown) {
        return;
      }
      if (prefs.pushPermissionExplicitlyDenied) return;
      if (await notificationsAreEnabled()) {
        prefs.returnVisitPushAskShown = true;
        return;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final status = await notificationAuthorizationStatus();
        if (status == AuthorizationStatus.denied ||
            status == AuthorizationStatus.deniedPermanently) {
          prefs.pushPermissionExplicitlyDenied = true;
          prefs.returnVisitPushAskShown = true;
          return;
        }
        if (status != AuthorizationStatus.notDetermined) {
          prefs.returnVisitPushAskShown = true;
          return;
        }
      }
      if (!NotificationPromptPolicy.shouldShowAutomatic(
        automaticShownCount: prefs.deferredPushModalShownCountV2,
        lastAutomaticShownAt: prefs.deferredPushLastAutomaticShownAt,
        now: DateTime.now(),
      )) {
        return;
      }
      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      prefs.returnVisitPushAskShown = true;
      await requestPushAuthorizationIfNotDetermined(
        source: 'return_visit',
        surface: NotificationPromptSurface.dailyCa,
        kind: NotificationPromptKind.automatic,
      );
    } catch (e, st) {
      debugPrint('maybeAskPushOnReturnVisit: $e');
      debugPrintStack(stackTrace: st);
    }
  }

  static String _localDayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static Future<void>? _postFirstTestAsk;

  /// Once, after the first finished quiz, for people who have not denied.
  ///
  /// This is the main ask, tied to tomorrow's Daily CA. People who never
  /// finish a test are covered by [maybeAskPushOnReturnVisit]. An explicit
  /// deny stays on the home banner, which can open system settings.
  static Future<void> maybeAskPushAfterFirstFinishedQuiz() {
    final existing = _postFirstTestAsk;
    if (existing != null) return existing;
    final future = _maybeAskPushAfterFirstFinishedQuizBody();
    _postFirstTestAsk = future;
    return future;
  }

  static Future<void> _maybeAskPushAfterFirstFinishedQuizBody() async {
    try {
      if (kIsWeb) return;
      final prefs = PrefsService(await SharedPreferences.getInstance());
      if (prefs.postFirstTestPushAskShown) return;
      if (!prefs.hasActivationMilestone(ActivationMilestones.firstTestDone)) {
        _postFirstTestAsk = null;
        return;
      }
      if (await notificationsAreEnabled()) {
        prefs.postFirstTestPushAskShown = true;
        return;
      }
      if (prefs.pushPermissionExplicitlyDenied) {
        prefs.postFirstTestPushAskShown = true;
        return;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final status = await notificationAuthorizationStatus();
        if (status == AuthorizationStatus.denied ||
            status == AuthorizationStatus.deniedPermanently) {
          prefs.pushPermissionExplicitlyDenied = true;
          prefs.postFirstTestPushAskShown = true;
          return;
        }
        if (status != AuthorizationStatus.notDetermined) {
          prefs.postFirstTestPushAskShown = true;
          return;
        }
      }
      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) {
        _postFirstTestAsk = null;
        return;
      }
      prefs.postFirstTestPushAskShown = true;
      await requestPushAuthorizationIfNotDetermined(
        source: 'post_first_test',
        surface: NotificationPromptSurface.dailyCa,
        kind: NotificationPromptKind.explicit,
      );
    } catch (e, st) {
      _postFirstTestAsk = null;
      debugPrint('maybeAskPushAfterFirstFinishedQuiz: $e');
      debugPrintStack(stackTrace: st);
    }
  }

  /// Prompts when notifications are not yet allowed.
  ///
  /// Always shows the in-app education sheet first (unless the user already
  /// tapped enable once); the OS dialog runs only if they tap the CTA.
  /// Automatic calls are capped and cooldown-gated by [NotificationPromptPolicy].
  ///
  /// iOS: only when [AuthorizationStatus.notDetermined].
  /// Android 13+: when POST_NOTIFICATIONS is not granted (treats pre-prompt as
  /// not-yet-asked, not denied — [notificationAuthorizationStatus] cannot distinguish).
  static Future<void> requestPushAuthorizationIfNotDetermined({
    String source = 'unknown',
    NotificationPromptSurface surface = NotificationPromptSurface.generic,
    NotificationPromptKind kind = NotificationPromptKind.explicit,
  }) async {
    if (kIsWeb) return;

    final inFlight = _educationPromptInFlight;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final future = _requestPushAuthorizationIfNotDeterminedBody(
      source: source,
      surface: surface,
      kind: kind,
    );
    _educationPromptInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_educationPromptInFlight, future)) {
        _educationPromptInFlight = null;
      }
    }
  }

  static Future<void> _requestPushAuthorizationIfNotDeterminedBody({
    required String source,
    required NotificationPromptSurface surface,
    required NotificationPromptKind kind,
  }) async {
    final prefs = PrefsService(await SharedPreferences.getInstance());
    // A deny cannot be re-asked with the system dialog. The home banner
    // sends those people to Settings.
    if (prefs.pushPermissionExplicitlyDenied) return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final sdkInt = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      if (sdkInt >= 33) {
        final enabled =
            await AppLocalNotificationsService.androidNotificationsEnabled();
        if (enabled == true) return;
      }
    } else {
      final status = await notificationAuthorizationStatus();
      if (status != AuthorizationStatus.notDetermined) return;
    }

    if (prefs.deferredPushPermissionSheetCompletedV1) {
      await requestPushAuthorizationAndSync(source: source);
      return;
    }

    if (kind == NotificationPromptKind.automatic &&
        !NotificationPromptPolicy.shouldShowAutomatic(
          automaticShownCount: prefs.deferredPushModalShownCountV2,
          lastAutomaticShownAt: prefs.deferredPushLastAutomaticShownAt,
          now: DateTime.now(),
        )) {
      return;
    }

    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;

    final accepted = await showDeferredPushPermissionSheet(
      ctx,
      source: source,
      surface: surface,
      kind: kind,
    );
    if (accepted != true) return;

    await requestPushAuthorizationAndSync(source: source);
  }

  /// System notification permission + token sync (call after user-facing prompt).
  static Future<AuthorizationStatus?> requestPushAuthorizationAndSync({
    String source = 'unknown',
  }) async {
    if (kIsWeb) return null;
    final inFlight = _pushPermissionRequestInFlight;
    if (inFlight != null) return inFlight;

    final future = () async {
      try {
        // Android 13+: explicitly request POST_NOTIFICATIONS runtime permission.
        if (defaultTargetPlatform == TargetPlatform.android) {
          final granted =
              await AppLocalNotificationsService.requestAndroidNotificationsPermissionIfNeeded();
          if (granted == false) {
            _logPushPermissionPromptResult(AuthorizationStatus.denied, source);
            return AuthorizationStatus.denied;
          }
        }
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
          // If the user just granted permission, ensure foreground delivery is visible.
          await FirebaseMessaging.instance
              .setForegroundNotificationPresentationOptions(
                alert: true,
                badge: true,
                sound: true,
              );
        }
        // #region agent log
        unawaited(
          CursorDebugLog.write(
            hypothesisId: 'A',
            location:
                'battle_messaging_service.dart:requestPushAuthorizationAndSync',
            message: 'requestPermission result',
            data: {'authStatus': settings.authorizationStatus.toString()},
          ),
        );
        // #endregion
        _logPushPermissionPromptResult(settings.authorizationStatus, source);
        await FcmTokenSyncService.syncForCurrentUser();
        _notifyNotificationPermissionMayHaveChanged();
        return settings.authorizationStatus;
      } finally {
        _pushPermissionRequestInFlight = null;
      }
    }();

    _pushPermissionRequestInFlight = future;
    return future;
  }

  static void _logPushPermissionPromptResult(
    AuthorizationStatus status,
    String source,
  ) {
    final allowsPush = notificationAuthorizationAllowsPush(status);
    logGlobalAnalytics(
      PushPermissionPromptResultEvent(
        status: notificationAuthorizationStatusLabel(status),
        allowsPush: allowsPush,
        source: source,
      ),
    );
    if (allowsPush) {
      logGlobalAnalytics(PushPermissionGrantedEvent(source: source));
    }
    unawaited(_rememberPushPromptOutcome(status, allowsPush: allowsPush));
  }

  static Future<void> _rememberPushPromptOutcome(
    AuthorizationStatus status, {
    required bool allowsPush,
  }) async {
    final prefs = PrefsService(await SharedPreferences.getInstance());
    if (allowsPush) {
      prefs.pushPermissionExplicitlyDenied = false;
      return;
    }
    if (status == AuthorizationStatus.denied ||
        status == AuthorizationStatus.deniedPermanently) {
      prefs.pushPermissionExplicitlyDenied = true;
    }
  }

  /// Returns the device token for storing on `users/{email}` (server targets invites).
  static Future<String?> refreshFcmToken() async {
    try {
      final t = await FirebaseMessaging.instance.getToken();
      // #region agent log
      unawaited(
        CursorDebugLog.write(
          hypothesisId: 'B',
          location: 'battle_messaging_service.dart:refreshFcmToken',
          message: 'FirebaseMessaging.getToken result',
          data: {'fcmTokenPresent': t != null && t.trim().isNotEmpty},
        ),
      );
      // #endregion
      return t;
    } catch (e, st) {
      debugPrint('BattleMessagingService.refreshFcmToken: $e');
      debugPrintStack(stackTrace: st);
      return null;
    }
  }
}
