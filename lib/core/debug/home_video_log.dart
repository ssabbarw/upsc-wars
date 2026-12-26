// ignore_for_file: avoid_print

import 'dart:developer' as developer;

/// Always-on Home explainer diagnostics for Play Store / release installs.
///
/// [upscWarsTrace] and [debugPrint] are silenced outside debug, so these lines
/// use [print] and show up in `adb logcat` as `I/flutter`.
void homeVideoLog(String message, {Object? error, StackTrace? stackTrace}) {
  final ts = DateTime.now().toUtc().toIso8601String();
  const tag = '[HomeVideo]';
  print('$tag $ts $message');
  if (error != null) {
    print('$tag $ts error: $error');
  }
  if (stackTrace != null) {
    print('$tag $ts stack:\n$stackTrace');
  }
  developer.log(
    message,
    name: 'HomeVideo',
    error: error,
    stackTrace: stackTrace,
    time: DateTime.now(),
  );
}

String homeVideoLogPreview(String raw, {int max = 240}) {
  final trimmed = raw.trim();
  if (trimmed.length <= max) return trimmed;
  return '${trimmed.substring(0, max)}…(${trimmed.length} chars)';
}
