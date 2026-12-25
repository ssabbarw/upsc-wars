import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'app/upsc_wars_app.dart';
import 'core/crashlytics/crashlytics_provider_observer.dart';
import 'core/debug/app_logging.dart';
import 'core/debug/upsc_wars_trace.dart';
import 'core/responsive/orientation_policy.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  configureAppLogging();

  // Never fetch fonts over the network at runtime.
  GoogleFonts.config.allowRuntimeFetching = false;
  // Profiling aid only: enables per-widget build timeline events. Never
  // enable in release — it inflates Build times in your measurements.
  debugProfileBuildsEnabled = !kReleaseMode;
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    upscWarsTrace(
      'FlutterError: ${details.exceptionAsString()}',
      error: details.exception,
      stackTrace: details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    upscWarsTrace(
      'PlatformDispatcher.onError',
      error: error,
      stackTrace: stack,
    );
    return false;
  };

  // Non-blocking: MainActivity.onCreate already calls enableEdgeToEdge().
  unawaited(OrientationPolicy.applyForInitialView());
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    // Matches enableEdgeToEdge() in MainActivity so insets are applied on
    // Android 14 and below, where the system does not force edge-to-edge.
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  }

  // Paint the first frame immediately (QuestionBankLoadingScreen) so Android
  // Vitals cold-start time is not blocked by Firebase, network auth, or
  // WorkManager initialization. Heavy startup work runs in appBootstrapProvider.
  runApp(
    const ProviderScope(
      observers: [CrashlyticsProviderObserver()],
      child: UpscWarsApp(),
    ),
  );
}
