import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';
import '../providers/prefs_provider.dart';
import '../providers/user_database_provider.dart';
import 'app_review_policy.dart';

/// Handles "rate/review" actions and enforces eligibility + cooldown policy.
final appReviewServiceProvider = Provider<AppReviewService>((ref) {
  return AppReviewService(ref);
});

final class AppReviewService {
  AppReviewService(this._ref);

  final Ref _ref;

  static const _iosAppStoreId = '1550273627';

  bool _inFlight = false;

  /// Requests the native OS in-app review dialog at a high-delight moment
  /// when the user satisfies [AppReviewPolicy] (min sessions, cap, cooldown).
  ///
  /// Never opens the external store listing automatically: if native review is
  /// unavailable on the device, this quietly no-ops.
  Future<bool> maybeRequestReview({
    required AppReviewTrigger trigger,
    Duration delay = AppReviewPolicy.screenSettleDelay,
  }) async {
    if (kIsWeb || _inFlight) return false;
    _inFlight = true;
    try {
      final prefs = await _ref.read(prefsServiceProvider.future);
      final completedSessions = await _ref
          .read(userDatabaseProvider)
          .sessionsDao
          .countCompletedSessions();

      final lastMs = prefs.appReviewLastPromptAtMs;
      final lastPromptedAt = lastMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastMs);
      final now = DateTime.now();

      final eligible = AppReviewPolicy.isEligible(
        completedSessions: completedSessions,
        promptCount: prefs.appReviewPromptCount,
        lastPromptedAt: lastPromptedAt,
        now: now,
      );
      if (!eligible) return false;

      if (delay > Duration.zero) {
        await Future<void>.delayed(delay);
      }

      final inApp = InAppReview.instance;
      final available = await inApp.isAvailable();
      if (!available) return false;

      prefs.appReviewPromptCount = prefs.appReviewPromptCount + 1;
      prefs.appReviewLastPromptAtMs = DateTime.now().millisecondsSinceEpoch;
      prefs.appReviewPromptShown = true;
      _ref.invalidate(prefsServiceProvider);

      await inApp.requestReview();
      return true;
    } catch (_) {
      return false;
    } finally {
      _inFlight = false;
    }
  }

  Future<void> requestReviewOnce() async {
    final p = await _ref.read(prefsServiceProvider.future);
    if (p.appReviewPromptShown) return;

    // Mark it immediately to satisfy "only once ever" even if the platform
    // dialog fails to show (some devices/OS versions silently no-op).
    p.appReviewPromptShown = true;
    _ref.invalidate(prefsServiceProvider);

    final inApp = InAppReview.instance;
    try {
      final available = await inApp.isAvailable();
      if (available) {
        await inApp.requestReview();
        return;
      }
    } catch (_) {
      // fall through to store listing
    }

    await openStoreListing();
  }

  /// Explicit user-initiated rate action (e.g. Notice Board CTA).
  /// Tries the OS in-app review flow first, falling back to the store listing.
  Future<void> requestReviewOrOpenStore() async {
    final inApp = InAppReview.instance;
    try {
      final available = await inApp.isAvailable();
      if (available) {
        await inApp.requestReview();
        return;
      }
    } catch (_) {
      // fall through to store listing
    }

    await openStoreListing();
  }

  Future<void> openStoreListing() async {
    // Prefer in_app_review store listing when possible.
    final inApp = InAppReview.instance;
    try {
      await inApp.openStoreListing(
        appStoreId: _iosAppStoreId,
        microsoftStoreId: null,
      );
      return;
    } catch (_) {
      // fall back to external URL
    }

    final url = defaultTargetPlatform == TargetPlatform.iOS
        ? AppConstants.appStoreUrl
        : AppConstants.playStoreUrl;
    final uri = Uri.parse(url);
    unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
  }
}
