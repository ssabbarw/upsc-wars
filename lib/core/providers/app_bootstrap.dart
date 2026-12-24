import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workmanager/workmanager.dart';

import '../analytics/posthog_bootstrap.dart';
import '../constants/prelims_debug_flags.dart';
import '../crashlytics/firebase_crashlytics_bootstrap.dart';
import '../database/question_bank_setup.dart';
import '../debug/upsc_wars_trace.dart';
import '../services/anonymous_auth_service.dart';
import '../services/battle_messaging_service.dart';
import '../services/firebase_in_app_messaging_service.dart';
import '../services/prelims_surfaces_refresh.dart';
import '../services/prelims_workmanager_callback.dart';
import 'prefs_provider.dart';

part 'app_bootstrap.g.dart';

/// Runs after the first frame is painted so Android cold start is not blocked.
/// Ensures SharedPreferences, the question bank, date formatting, Firebase, and
/// analytics are ready before [_RootMaterialApp] mounts, while deferring slow
/// network/background work (anonymous auth, WorkManager, surfaces refresh).
@Riverpod(keepAlive: true)
Future<void> appBootstrap(Ref ref) async {
  final prefsFuture = ref.watch(sharedPreferencesProvider.future);

  await Future.wait([
    // Date symbols for every app language, so `DateFormat` follows
    // `Intl.defaultLocale` (set from the app language) without a load gap.
    initializeDateFormatting('en'),
    initializeDateFormatting('hi'),
    prefsFuture.then(QuestionBankSetup.ensureReady),
    _initFirebaseAndServices(),
    PostHogBootstrap.setup(),
  ]);

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    unawaited(_initAndroidWorkmanager());
  }
  unawaited(PrelimsSurfacesRefresh.refreshAllSurfaces());
}

Future<void> _initFirebaseAndServices() async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp();
  }

  // Never block startup on a network round-trip; _RootMaterialApp listens to
  // authStateChangesProvider and syncs analytics/restore once signed in.
  unawaited(AnonymousAuthService.ensureSignedIn());

  await Future.wait([
    setupFirebaseCrashlytics(),
    FirebaseInAppMessagingService.initializeAfterFirebase(),
    _captureInitialNotification(),
  ]);
}

Future<void> _captureInitialNotification() async {
  try {
    final openedFromNotification = await FirebaseMessaging.instance
        .getInitialMessage();
    upscWarsTrace(
      'bootstrap: getInitialMessage data='
      '${openedFromNotification == null ? 'null' : openedFromNotification.data.toString()}',
    );
    if (openedFromNotification != null) {
      BattleMessagingService.setPendingOpenedNotification(
        openedFromNotification,
      );
    }
  } catch (e, st) {
    upscWarsTrace('bootstrap: getInitialMessage error', error: e, stackTrace: st);
  }
}

Future<void> _initAndroidWorkmanager() async {
  try {
    await Workmanager().initialize(prelimsWorkmanagerCallbackDispatcher);
    await Workmanager().registerPeriodicTask(
      PrelimsSurfacesRefresh.periodicTaskUniqueName,
      PrelimsSurfacesRefresh.periodicTaskName,
      frequency: PrelimsDebugFlags.surfacesEveryMinute
          ? const Duration(minutes: 1)
          : const Duration(hours: 24),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } catch (e, st) {
    upscWarsTrace('bootstrap: workmanager init error', error: e, stackTrace: st);
  }
}
