import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Installs global error handlers and enables collection (mobile/desktop only).
Future<void> setupFirebaseCrashlytics() async {
  if (kIsWeb) {
    FlutterError.onError = FlutterError.dumpErrorToConsole;
    return;
  }

  // Debug runs (hot reload, half-edited code) would pollute production reports.
  await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
    !kDebugMode,
  );

  FlutterError.onError = (FlutterErrorDetails details) {
    FirebaseCrashlytics.instance.recordFlutterFatalError(details);
    if (kDebugMode) {
      FlutterError.dumpErrorToConsole(details);
    }
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  final previousErrorWidgetBuilder = ErrorWidget.builder;
  ErrorWidget.builder = (FlutterErrorDetails details) {
    FirebaseCrashlytics.instance.recordFlutterError(details);
    return previousErrorWidgetBuilder(details);
  };
}

/// Non-fatal: startup/bootstrap failed after Firebase is ready.
Future<void> reportBootstrapFailure(Object error, StackTrace stack) async {
  if (kIsWeb || Firebase.apps.isEmpty) return;
  await FirebaseCrashlytics.instance.recordError(
    error,
    stack,
    reason: 'app_bootstrap',
    fatal: false,
  );
}
