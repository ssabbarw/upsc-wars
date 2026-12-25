import 'package:flutter/foundation.dart';

/// Silences [debugPrint] / [debugPrintStack] outside debug builds.
///
/// Call from every Dart entry point, including background isolates.
void configureAppLogging() {
  if (kDebugMode) return;
  debugPrint = (String? message, {int? wrapWidth}) {};
}
