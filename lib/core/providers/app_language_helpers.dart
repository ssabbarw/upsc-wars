import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../analytics/analytics.dart';
import '../analytics/analytics_events.dart';
import 'catalog_providers.dart';
import 'prefs_provider.dart';

/// True while [persistAppLanguage] is applying a new EN / हि choice.
class LanguageSwitchBusy extends Notifier<bool> {
  @override
  bool build() => false;

  void setBusy(bool value) => state = value;
}

final languageSwitchBusyProvider =
    NotifierProvider<LanguageSwitchBusy, bool>(LanguageSwitchBusy.new);

/// Normalizes persisted question/UI language to `en` or `hi`.
String normalizeAppLanguage(String? lang) {
  if (lang == 'hi') return 'hi';
  return 'en';
}

/// Watches the saved language; uses [fallback] while prefs are loading.
String watchAppLanguage(WidgetRef ref, {String fallback = 'en'}) {
  return ref
      .watch(prefsServiceProvider)
      .maybeWhen(
        data: (prefs) => normalizeAppLanguage(prefs.language),
        orElse: () => fallback,
      );
}

/// The switch overlay appears only if applying the language takes longer than
/// this, so fast switches never flash a spinner.
const appLanguageSwitchLoaderDelay = Duration(milliseconds: 200);

/// Persists [lang], showing the app-level overlay only when the switch is slow.
///
/// Call this after the toggle has already flipped its selected segment.
Future<void> switchAppLanguage(
  BuildContext context,
  WidgetRef ref,
  String lang,
) async {
  final normalized = normalizeAppLanguage(lang);
  final prefs = await ref.read(prefsServiceProvider.future);
  if (!context.mounted) return;
  if (normalizeAppLanguage(prefs.language) == normalized) {
    prefs.languageChosen = true;
    return;
  }

  // Paint the new EN / हि selection before the locale rebuild.
  await WidgetsBinding.instance.endOfFrame;
  if (!context.mounted) return;

  final busy = ref.read(languageSwitchBusyProvider.notifier);
  final showLoader = Timer(
    appLanguageSwitchLoaderDelay,
    () => busy.setBusy(true),
  );
  try {
    await persistAppLanguage(ref, lang);
  } finally {
    showLoader.cancel();
    busy.setBusy(false);
  }
}

/// Persists the user's EN / Hindi choice for future tests and reviews.
///
/// Prefer [switchAppLanguage] from a language control.
Future<void> persistAppLanguage(WidgetRef ref, String lang) async {
  final normalized = normalizeAppLanguage(lang);
  final prefs = await ref.read(prefsServiceProvider.future);
  final previous = normalizeAppLanguage(prefs.language);
  prefs.languageChosen = true;
  if (previous == normalized) return;

  prefs.language = normalized;
  ref.invalidate(appLanguageProvider);
  await ref.read(appLanguageProvider.future);
  unawaited(
    Analytics.track(
      ref,
      AppLanguageSwitchedEvent(fromLanguage: previous, toLanguage: normalized),
    ).catchError((Object _) {}),
  );
}
