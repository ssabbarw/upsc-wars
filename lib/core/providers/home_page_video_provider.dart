import 'dart:convert';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../shared/utils/youtube_video_id.dart';
import 'kill_switch_provider.dart';
import 'prefs_provider.dart';
import 'understand_home_dismiss_provider.dart';

part 'home_page_video_provider.g.dart';

/// Remote Config key; value is JSON:
/// `{ "video_link": "https://...", "message": "...", "version": 1 }`
///
/// Optional: `title`, `cta_label`, `thumbnail_url`, `duration` (e.g. "1:20"),
/// `orientation` (`auto` | `landscape` | `portrait`),
/// `layout` (`hero` | `compact`).
const homePageVideoRemoteConfigKey = 'home_page_video';

enum HomePageVideoOrientation { auto, landscape, portrait }

enum HomePageVideoLayout { hero, compact }

/// Parsed [homePageVideoRemoteConfigKey] payload.
final class HomePageVideoPayload {
  const HomePageVideoPayload({
    required this.videoUrl,
    required this.message,
    required this.version,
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
  final String title;
  final String ctaLabel;
  final String? thumbnailUrl;
  final String duration;
  final HomePageVideoOrientation orientation;
  final HomePageVideoLayout layout;

  static HomePageVideoPayload? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      final link = _readVideoLink(map);
      if (link == null || link.isEmpty) return null;
      final version = _readVersion(map);
      if (version == null || version < 1) return null;
      final message = map['message'] is String
          ? map['message'] as String
          : '${map['message'] ?? ''}';
      final thumb = _readString(map, 'thumbnail_url', 'thumbnailUrl');
      final thumbUri = Uri.tryParse(thumb);
      return HomePageVideoPayload(
        videoUrl: link,
        message: message,
        version: version,
        title: _readString(map, 'title', 'title'),
        ctaLabel: _readString(map, 'cta_label', 'ctaLabel'),
        thumbnailUrl:
            thumbUri != null && thumbUri.hasScheme && thumbUri.hasAuthority
            ? thumb
            : null,
        duration: _readString(map, 'duration', 'duration'),
        orientation: switch (_readString(
          map,
          'orientation',
          'orientation',
        ).toLowerCase()) {
          'landscape' || 'horizontal' => HomePageVideoOrientation.landscape,
          'portrait' || 'vertical' => HomePageVideoOrientation.portrait,
          _ => HomePageVideoOrientation.auto,
        },
        layout: _readString(map, 'layout', 'layout').toLowerCase() == 'compact'
            ? HomePageVideoLayout.compact
            : HomePageVideoLayout.hero,
      );
    } on Object {
      return null;
    }
  }

  static String _readString(
    Map<String, dynamic> map,
    String snakeKey,
    String camelKey,
  ) {
    final v = map[snakeKey] ?? map[camelKey];
    return v is String ? v.trim() : '';
  }

  static String? _readVideoLink(Map<String, dynamic> map) {
    final v = map['video_link'] ?? map['videoLink'] ?? map['url'];
    if (v is String && v.trim().isNotEmpty) return v.trim();
    return null;
  }

  static int? _readVersion(Map<String, dynamic> map) {
    final v = map['version'];
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }
}

/// Debug-only preview when RC is empty / invalid. Never used in release.
const _debugHomePageVideoJson =
    '{"video_link":"https://www.youtube.com/shorts/H8pCsbqNLZE","title":"What is UPSC Wars?","message":"Watch this tip","duration":"1:00","version":101}';

@Riverpod(keepAlive: true)
Future<HomePageVideoPayload?> homePageVideoPayload(Ref ref) async {
  if (kIsWeb) return null;
  await ref.watch(killSwitchProvider.future);
  final raw = FirebaseRemoteConfig.instance
      .getString(homePageVideoRemoteConfigKey)
      .trim();
  var parsed = HomePageVideoPayload.tryParse(raw);

  // Production: empty RC or bad YouTube id → hide the banner.
  if (!kDebugMode) {
    if (parsed == null) return null;
    if (extractYoutubeVideoId(parsed.videoUrl) == null) return null;
    return parsed;
  }

  // Debug: fall back to a local Shorts preview so layout can be checked.
  parsed ??= HomePageVideoPayload.tryParse(_debugHomePageVideoJson);
  if (parsed != null && extractYoutubeVideoId(parsed.videoUrl) == null) {
    return HomePageVideoPayload.tryParse(_debugHomePageVideoJson);
  }
  return parsed;
}

@Riverpod(keepAlive: true)
Future<HomePageVideoPayload?> homePageVideoVisible(Ref ref) async {
  final payload = await ref.watch(homePageVideoPayloadProvider.future);
  if (payload == null) return null;
  final uri = Uri.tryParse(payload.videoUrl);
  if (uri == null || !(uri.hasScheme && uri.hasAuthority)) return null;
  final prefs = await ref.watch(prefsServiceProvider.future);
  final session = ref.watch(understandHomeSessionHiddenProvider);
  final videoKey = UnderstandHomeDismissKeys.video(payload.version);
  // Legacy permanent dismiss + two-strike soft/permanent.
  if (prefs.homePageVideoDismissedVersion >= payload.version) return null;
  if (isUnderstandHomeHidden(prefs, session, videoKey)) return null;
  return payload;
}
