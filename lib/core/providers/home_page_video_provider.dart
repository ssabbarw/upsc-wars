import 'dart:async';
import 'dart:convert';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../shared/utils/explainer_video_cache.dart';
import '../../shared/utils/youtube_video_id.dart';
import '../debug/home_video_log.dart';
import 'app_language_helpers.dart';
import 'kill_switch_provider.dart';
import 'prefs_provider.dart';
import 'understand_home_dismiss_provider.dart';

part 'home_page_video_provider.g.dart';

/// Remote Config key; value is JSON:
/// `{ "video_link": "https://...", "message": "...", "version": 1 }`
///
/// Supports in-app MP4 playback via `stream_url` / `stream_url_hi`, optional
/// `poster_url`, `title` / `title_hi`, `message_hi`, `cta_label`, `duration`,
/// `orientation` (`auto` | `landscape` | `portrait`), `layout` (`hero` | `compact`),
/// and a `videos` array for multiple explainer/feature walkthrough videos.
const homePageVideoRemoteConfigKey = 'home_page_video';

enum HomePageVideoOrientation { auto, landscape, portrait }

enum HomePageVideoLayout { hero, compact }

/// A single explainer video item (either the primary video or an item in `videos`).
final class ExplainerVideoItem {
  const ExplainerVideoItem({
    required this.id,
    this.streamUrl,
    this.streamUrlHi,
    this.videoUrl = '',
    this.posterUrl,
    this.title = '',
    this.titleHi = '',
    this.message = '',
    this.messageHi = '',
    this.ctaLabel = '',
    this.ctaLabelHi = '',
    this.duration = '',
    this.orientation = HomePageVideoOrientation.auto,
  });

  final String id;
  final String? streamUrl;
  final String? streamUrlHi;
  final String videoUrl;
  final String? posterUrl;
  final String title;
  final String titleHi;
  final String message;
  final String messageHi;
  final String ctaLabel;
  final String ctaLabelHi;
  final String duration;
  final HomePageVideoOrientation orientation;

  String? effectiveStreamUrl({required bool isHindi}) {
    if (isHindi && streamUrlHi != null && streamUrlHi!.isNotEmpty) {
      return streamUrlHi;
    }
    return (streamUrl != null && streamUrl!.isNotEmpty) ? streamUrl : null;
  }

  bool hasNativeStream({required bool isHindi}) =>
      effectiveStreamUrl(isHindi: isHindi) != null;

  bool get hasValidSource =>
      (streamUrl != null && streamUrl!.isNotEmpty) ||
      (streamUrlHi != null && streamUrlHi!.isNotEmpty) ||
      extractYoutubeVideoId(videoUrl) != null;

  String effectiveTitle({required bool isHindi}) =>
      (isHindi && titleHi.isNotEmpty) ? titleHi : title;

  String effectiveMessage({required bool isHindi}) =>
      (isHindi && messageHi.isNotEmpty) ? messageHi : message;

  String effectiveCta({required bool isHindi}) =>
      (isHindi && ctaLabelHi.isNotEmpty) ? ctaLabelHi : ctaLabel;

  static ExplainerVideoItem? tryParseMap(
    Map<String, dynamic> map, {
    required String fallbackId,
  }) {
    final streamUrl = _readValidUrl(map, 'stream_url', 'streamUrl');
    final streamUrlHi = _readValidUrl(map, 'stream_url_hi', 'streamUrlHi');
    final videoLink = _readVideoLink(map) ?? '';
    if (streamUrl == null && streamUrlHi == null && videoLink.isEmpty) {
      return null;
    }
    final posterUrl =
        _readValidUrl(map, 'poster_url', 'posterUrl') ??
        _readValidUrl(map, 'thumbnail_url', 'thumbnailUrl');
    final rawId = _readString(map, 'id', 'id');
    return ExplainerVideoItem(
      id: rawId.isNotEmpty ? rawId : fallbackId,
      streamUrl: streamUrl,
      streamUrlHi: streamUrlHi,
      videoUrl: videoLink,
      posterUrl: posterUrl,
      title: _readString(map, 'title', 'title'),
      titleHi: _readString(map, 'title_hi', 'titleHi'),
      message: _readString(map, 'message', 'message'),
      messageHi: _readString(map, 'message_hi', 'messageHi'),
      ctaLabel: _readString(map, 'cta_label', 'ctaLabel'),
      ctaLabelHi: _readString(map, 'cta_label_hi', 'ctaLabelHi'),
      duration: _readString(map, 'duration', 'duration'),
      orientation: _parseOrientation(
        _readString(map, 'orientation', 'orientation'),
      ),
    );
  }
}

/// Parsed [homePageVideoRemoteConfigKey] payload.
final class HomePageVideoPayload {
  const HomePageVideoPayload({
    required this.videoUrl,
    required this.message,
    required this.version,
    required this.videos,
    this.title = '',
    this.ctaLabel = '',
    this.thumbnailUrl,
    this.duration = '',
    this.orientation = HomePageVideoOrientation.auto,
    this.layout = HomePageVideoLayout.hero,
  });

  final String videoUrl;
  final String message;
  final int version;
  final List<ExplainerVideoItem> videos;
  final String title;
  final String ctaLabel;
  final String? thumbnailUrl;
  final String duration;
  final HomePageVideoOrientation orientation;
  final HomePageVideoLayout layout;

  ExplainerVideoItem get primaryVideo => videos.first;
  bool get hasMultipleVideos => videos.length > 1;

  static HomePageVideoPayload? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      homeVideoLog('parse skip: empty home_page_video JSON');
      return null;
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) {
        homeVideoLog(
          'parse fail: JSON is ${decoded.runtimeType}, expected object',
        );
        return null;
      }
      final map = Map<String, dynamic>.from(decoded);
      final version = _readVersion(map);
      if (version == null || version < 1) {
        homeVideoLog('parse fail: version=${map['version']}');
        return null;
      }

      final parsedVideos = <ExplainerVideoItem>[];
      final rawVideos = map['videos'];
      if (rawVideos is List) {
        for (var i = 0; i < rawVideos.length; i++) {
          final entry = rawVideos[i];
          if (entry is Map) {
            final item = ExplainerVideoItem.tryParseMap(
              Map<String, dynamic>.from(entry),
              fallbackId: 'video_${version}_$i',
            );
            if (item != null) parsedVideos.add(item);
          }
        }
      }

      // Backward-compatible top-level video fields (used as primary if `videos`
      // is absent, or prepended if top-level has its own stream/link and wasn't
      // already listed).
      final topItem = ExplainerVideoItem.tryParseMap(
        map,
        fallbackId: 'main_v$version',
      );
      if (parsedVideos.isEmpty) {
        if (topItem == null) {
          homeVideoLog(
            'parse fail: no stream_url/stream_url_hi/video_link '
            'keys=${map.keys.toList()}',
          );
          return null;
        }
        parsedVideos.add(topItem);
      }

      final primary = parsedVideos.first;
      return HomePageVideoPayload(
        videoUrl: primary.videoUrl,
        message: primary.message,
        version: version,
        videos: List.unmodifiable(parsedVideos),
        title: primary.title,
        ctaLabel: primary.ctaLabel,
        thumbnailUrl: primary.posterUrl,
        duration: primary.duration,
        orientation: primary.orientation,
        layout: _readString(map, 'layout', 'layout').toLowerCase() == 'compact'
            ? HomePageVideoLayout.compact
            : HomePageVideoLayout.hero,
      );
    } on Object catch (e, st) {
      homeVideoLog('parse fail: exception', error: e, stackTrace: st);
      return null;
    }
  }
}

String? _readVideoLink(Map<String, dynamic> map) {
  final v = map['video_link'] ?? map['videoLink'] ?? map['url'];
  if (v is String && v.trim().isNotEmpty) return v.trim();
  return null;
}

String? _readValidUrl(
  Map<String, dynamic> map,
  String snakeKey,
  String camelKey,
) {
  final raw = _readString(map, snakeKey, camelKey);
  if (raw.isEmpty) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || !(uri.hasScheme && uri.hasAuthority)) return null;
  return raw;
}

String _readString(Map<String, dynamic> map, String snakeKey, String camelKey) {
  final v = map[snakeKey] ?? map[camelKey];
  return v is String ? v.trim() : '';
}

int? _readVersion(Map<String, dynamic> map) {
  final v = map['version'];
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim());
  return null;
}

HomePageVideoOrientation _parseOrientation(String raw) {
  return switch (raw.toLowerCase()) {
    'landscape' || 'horizontal' => HomePageVideoOrientation.landscape,
    'portrait' || 'vertical' => HomePageVideoOrientation.portrait,
    _ => HomePageVideoOrientation.auto,
  };
}

/// Null when RC is empty or has no playable source. Home then hides the
/// Understand UPSC Wars video card.
@Riverpod(keepAlive: true)
Future<HomePageVideoPayload?> homePageVideoPayload(Ref ref) async {
  if (kIsWeb) {
    homeVideoLog('payload skip: web');
    return null;
  }
  await ref.watch(killSwitchProvider.future);
  final rc = FirebaseRemoteConfig.instance;
  final value = rc.getValue(homePageVideoRemoteConfigKey);
  final raw = value.asString().trim();
  homeVideoLog(
    'payload read source=${value.source} status=${rc.lastFetchStatus} '
    'len=${raw.length} preview=${homeVideoLogPreview(raw)}',
  );
  final parsed = HomePageVideoPayload.tryParse(raw);
  if (parsed == null) {
    homeVideoLog('payload hidden: parse returned null');
    return null;
  }
  if (!parsed.primaryVideo.hasValidSource) {
    homeVideoLog('payload hidden: primary video has no playable source');
    return null;
  }
  final prefs = await ref.watch(prefsServiceProvider.future);
  final isHindi = normalizeAppLanguage(prefs.language) == 'hi';
  final streamUrl = parsed.primaryVideo.effectiveStreamUrl(isHindi: isHindi);
  homeVideoLog(
    'payload parsed version=${parsed.version} id=${parsed.primaryVideo.id} '
    'lang=${isHindi ? 'hi' : 'en'} stream=$streamUrl '
    'poster=${parsed.thumbnailUrl}',
  );
  if (streamUrl != null && !await ExplainerVideoCache.isAvailable(streamUrl)) {
    homeVideoLog('payload hidden: stream not available $streamUrl');
    return null;
  }
  homeVideoLog('payload ready version=${parsed.version}');
  return parsed;
}

@Riverpod(keepAlive: true)
Future<HomePageVideoPayload?> homePageVideoVisible(Ref ref) async {
  final payload = await ref.watch(homePageVideoPayloadProvider.future);
  if (payload == null) {
    homeVideoLog('visible=false: payload is null');
    return null;
  }
  if (!payload.primaryVideo.hasValidSource) {
    homeVideoLog('visible=false: no playable source');
    return null;
  }
  final prefs = await ref.watch(prefsServiceProvider.future);
  final session = ref.watch(understandHomeSessionHiddenProvider);
  final videoKey = UnderstandHomeDismissKeys.video(payload.version);
  // Legacy permanent dismiss + two-strike soft/permanent.
  if (prefs.homePageVideoDismissedVersion >= payload.version) {
    homeVideoLog(
      'visible=false: dismissedVersion=${prefs.homePageVideoDismissedVersion} '
      'payloadVersion=${payload.version}',
    );
    return null;
  }
  if (isUnderstandHomeHidden(prefs, session, videoKey)) {
    homeVideoLog(
      'visible=false: understand-home hidden key=$videoKey '
      'count=${prefs.understandHomeDismissCount(videoKey)} '
      'session=$session',
    );
    return null;
  }
  homeVideoLog('visible=true version=${payload.version} key=$videoKey');
  return payload;
}

/// Tracks which explainer video IDs the user has finished watching.
class WatchedExplainerVideos extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final prefs = ref.watch(prefsServiceProvider).asData?.value;
    return prefs?.watchedExplainerVideoIds ?? const {};
  }

  void markWatched(String videoId) {
    if (videoId.isEmpty || state.contains(videoId)) return;
    final next = {...state, videoId};
    state = next;
    unawaited(_persist(next));
  }

  Future<void> _persist(Set<String> ids) async {
    final prefs = await ref.read(prefsServiceProvider.future);
    prefs.watchedExplainerVideoIds = ids;
  }
}

final watchedExplainerVideosProvider =
    NotifierProvider<WatchedExplainerVideos, Set<String>>(
      WatchedExplainerVideos.new,
    );
