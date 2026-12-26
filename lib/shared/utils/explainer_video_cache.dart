import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:video_player/video_player.dart';

import '../../core/debug/home_video_log.dart';

/// Disk cache + single-slot pre-warmer for explainer MP4 videos so playback
/// inside the bottom sheet starts on frame 1.
abstract final class ExplainerVideoCache {
  static final CacheManager _cache = CacheManager(
    Config(
      'explainer_video_cache',
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 10,
    ),
  );

  static String? _warmUrl;
  static VideoPlayerController? _warmController;
  static Future<void>? _warmInit;
  static final Map<String, Future<bool>> _availability = {};

  /// Returns true when [url] is already cached on disk or responds to a quick
  /// HTTP HEAD request with 2xx (cached in memory for this session).
  static Future<bool> isAvailable(String url) {
    final existing = _availability[url];
    if (existing != null) {
      homeVideoLog('availability memo hit $url');
      return existing;
    }
    return _availability.putIfAbsent(url, () => _probeAvailable(url));
  }

  static Future<bool> _probeAvailable(String url) async {
    if (kIsWeb) {
      homeVideoLog('availability skip: web');
      return false;
    }
    try {
      final cached = await _cache.getFileFromCache(url);
      if (cached != null && await cached.file.exists()) {
        homeVideoLog('availability cache hit $url');
        return true;
      }
      homeVideoLog('availability cache miss $url');
    } on Object catch (e, st) {
      homeVideoLog('availability cache read failed', error: e, stackTrace: st);
    }
    final uri = Uri.tryParse(url);
    if (uri == null) {
      homeVideoLog('availability fail: bad url $url');
      return false;
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 2500);
    final sw = Stopwatch()..start();
    try {
      homeVideoLog('availability HEAD start timeout=2500ms $url');
      final req = await client
          .headUrl(uri)
          .timeout(const Duration(milliseconds: 2500));
      final res = await req.close().timeout(const Duration(milliseconds: 2500));
      await res.drain<void>();
      final ok = res.statusCode >= 200 && res.statusCode < 300;
      homeVideoLog(
        'availability HEAD done status=${res.statusCode} ok=$ok '
        'ms=${sw.elapsedMilliseconds}',
      );
      return ok;
    } on Object catch (e, st) {
      homeVideoLog(
        'availability HEAD failed ms=${sw.elapsedMilliseconds}',
        error: e,
        stackTrace: st,
      );
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// Pre-initializes a [VideoPlayerController] for [url] in the background and
  /// caches the MP4 to disk for instant repeat opens.
  static Future<void> prewarm(String? url) async {
    if (kIsWeb || url == null || url.isEmpty) return;
    if (_warmUrl == url && _warmController != null) return;

    await _disposeWarm();
    _warmUrl = url;

    final controller = await createController(url);
    if (_warmUrl != url) {
      unawaited(controller.dispose());
      return;
    }
    _warmController = controller;
    _warmInit = controller.initialize().catchError((Object _) {
      if (_warmController == controller) {
        _warmUrl = null;
        _warmController = null;
        _warmInit = null;
      }
      unawaited(controller.dispose());
    });
  }

  /// Starts [prewarm] if needed and waits until the player is initialized.
  ///
  /// Times out so a slow network cannot block onboarding or Home forever.
  static Future<void> waitUntilWarm(
    String? url, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    if (kIsWeb || url == null || url.isEmpty) return;
    try {
      await () async {
        await prewarm(url);
        final init = _warmInit;
        if (_warmUrl != url || init == null) return;
        await init;
      }().timeout(timeout);
    } on Object {
      // The sheet can still initialize on open.
    }
  }

  /// Transfers ownership of a pre-warmed controller for [url] to the caller,
  /// along with its initialization future (already completed if warm).
  static ({VideoPlayerController controller, Future<void> init})? takePrewarmed(
    String url,
  ) {
    if (_warmUrl != url || _warmController == null || _warmInit == null) {
      return null;
    }
    final result = (controller: _warmController!, init: _warmInit!);
    _warmUrl = null;
    _warmController = null;
    _warmInit = null;
    return result;
  }

  /// Creates a [VideoPlayerController] backed by the local disk cache when
  /// available, or streams over the network while caching in the background.
  static Future<VideoPlayerController> createController(String url) async {
    if (!kIsWeb) {
      try {
        final cached = await _cache.getFileFromCache(url);
        if (cached != null && await cached.file.exists()) {
          return VideoPlayerController.file(cached.file);
        }
        // Not cached yet: download in background so next open is instant.
        unawaited(
          _cache.downloadFile(url).then((_) {}, onError: (Object _) {}),
        );
      } on Object {
        // Fall through to network playback.
      }
    }
    return VideoPlayerController.networkUrl(Uri.parse(url));
  }

  static Future<void> _disposeWarm() async {
    final old = _warmController;
    _warmUrl = null;
    _warmController = null;
    _warmInit = null;
    if (old != null) await old.dispose();
  }
}
