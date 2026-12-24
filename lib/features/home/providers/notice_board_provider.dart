import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/providers/kill_switch_provider.dart';
import '../../../core/providers/prefs_provider.dart';

/// Remote Config key holding the active Notice Board document ID.
/// Empty string or `"0"` hides the Notice Board.
const noticeBoardRemoteConfigKey = 'notice_board_id';

/// Firestore collection storing Notice Board documents.
const noticeBoardCollection = 'notice_board';

/// Supported Notice Board message types.
enum NoticeBoardType { message, link, review }

Uri? _parseHttpUri(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
    return null;
  }
  return uri;
}

/// Bilingual text field (`en` and/or `hi`). Falls back to the other language
/// whenever the requested language is missing or empty.
final class LocalizedNoticeText {
  const LocalizedNoticeText({this.en, this.hi});

  final String? en;
  final String? hi;

  bool get hasAny =>
      (en != null && en!.isNotEmpty) || (hi != null && hi!.isNotEmpty);

  /// Returns the text for [lang] (`'en'` or `'hi'`), falling back to the
  /// other language if unavailable.
  String? resolve(String lang) {
    final primary = lang == 'hi' ? hi : en;
    if (primary != null && primary.isNotEmpty) return primary;
    final fallback = lang == 'hi' ? en : hi;
    if (fallback != null && fallback.isNotEmpty) return fallback;
    return null;
  }

  /// Parses either:
  /// - a plain string at [baseKey] (treated as `en`) plus optional
  ///   `${baseKey}_en` / `${baseKey}_hi`, OR
  /// - a `{ "en": "...", "hi": "..." }` map at [baseKey].
  static LocalizedNoticeText fromMap(
    Map<String, dynamic> data,
    String baseKey,
  ) {
    String? clean(Object? v) {
      if (v is String) {
        final t = v.trim();
        if (t.isNotEmpty) return t;
      }
      return null;
    }

    String? en;
    String? hi;

    final raw = data[baseKey];
    if (raw is Map) {
      en = clean(raw['en']);
      hi = clean(raw['hi']);
    } else {
      en = clean(raw);
    }

    en ??= clean(data['${baseKey}_en']);
    hi ??= clean(data['${baseKey}_hi']);

    return LocalizedNoticeText(en: en, hi: hi);
  }
}

/// Parsed document from `notice_board/{id}`.
final class NoticeBoardMessage {
  const NoticeBoardMessage({
    required this.id,
    required this.html,
    required this.title,
    required this.type,
    this.link,
    this.linkIos,
    this.ctaLabel = const LocalizedNoticeText(),
    this.bell = false,
  });

  static const defaultTitleEn = 'Notice Board';
  static const defaultTitleHi = 'नोटिस बोर्ड';

  final String id;
  final LocalizedNoticeText html;
  final LocalizedNoticeText title;
  final NoticeBoardType type;
  final String? link;
  final String? linkIos;
  final LocalizedNoticeText ctaLabel;
  final bool bell;

  Uri? get parsedLinkUri {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _parseHttpUri(linkIos) ?? _parseHttpUri(link);
    }
    return _parseHttpUri(link);
  }

  bool get hasCta => switch (type) {
    NoticeBoardType.message => false,
    NoticeBoardType.link => parsedLinkUri != null,
    NoticeBoardType.review => true,
  };

  String resolveHtml(String lang) => html.resolve(lang) ?? '';

  String resolveTitle(String lang) =>
      title.resolve(lang) ?? (lang == 'hi' ? defaultTitleHi : defaultTitleEn);

  String resolveCtaLabel(String lang) {
    final custom = ctaLabel.resolve(lang);
    if (custom != null) return custom;
    return switch (type) {
      NoticeBoardType.message => '',
      NoticeBoardType.link => lang == 'hi' ? 'खोलें' : 'Open',
      NoticeBoardType.review => lang == 'hi' ? 'ऐप रेट करें' : 'Rate App',
    };
  }

  /// Returns `null` when `html` is missing in both languages. `type` is only
  /// read for `"review"`; otherwise a valid `link` decides whether a CTA shows.
  static NoticeBoardMessage? fromFirestore(
    String id,
    Map<String, dynamic>? data,
  ) {
    if (data == null) return null;

    final html = LocalizedNoticeText.fromMap(data, 'html');
    if (!html.hasAny) return null;

    final rawLink = data['link'];
    final link = rawLink is String && rawLink.trim().isNotEmpty
        ? rawLink.trim()
        : null;

    final rawLinkIos = data['link_ios'];
    final linkIos = rawLinkIos is String && rawLinkIos.trim().isNotEmpty
        ? rawLinkIos.trim()
        : null;

    final effectiveUri = defaultTargetPlatform == TargetPlatform.iOS
        ? (_parseHttpUri(linkIos) ?? _parseHttpUri(link))
        : _parseHttpUri(link);

    final rawType = data['type'];
    final isReview =
        rawType is String && rawType.trim().toLowerCase() == 'review';
    final type = isReview
        ? NoticeBoardType.review
        : (effectiveUri != null
              ? NoticeBoardType.link
              : NoticeBoardType.message);

    return NoticeBoardMessage(
      id: id,
      html: html,
      title: LocalizedNoticeText.fromMap(data, 'title'),
      type: type,
      link: link,
      linkIos: linkIos,
      ctaLabel: LocalizedNoticeText.fromMap(data, 'cta_label'),
      bell: data['bell'] == true,
    );
  }
}

/// Active Notice Board message, or `null` when Remote Config has no ID
/// (or `"0"`) or the Firestore document is missing/incomplete.
final noticeBoardProvider = FutureProvider<NoticeBoardMessage?>((ref) async {
  if (kIsWeb) return null;
  await ref.watch(killSwitchProvider.future);
  final docId = FirebaseRemoteConfig.instance
      .getString(noticeBoardRemoteConfigKey)
      .trim();
  if (docId.isEmpty || docId == '0') return null;

  try {
    final doc = await FirebaseFirestore.instance
        .collection(noticeBoardCollection)
        .doc(docId)
        .get();
    if (!doc.exists) return null;
    return NoticeBoardMessage.fromFirestore(docId, doc.data());
  } on Object catch (e) {
    debugPrint('noticeBoardProvider fetch failed for $docId: $e');
    return null;
  }
});

/// In-memory seen ID so the bell hides immediately on tap without waiting for
/// SharedPreferences reload.
class _NoticeBoardSessionSeenNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void markSeen(String id) => state = id;
}

final _noticeBoardSessionSeenProvider =
    NotifierProvider<_NoticeBoardSessionSeenNotifier, String?>(
      _NoticeBoardSessionSeenNotifier.new,
    );

/// Whether the home app-bar bell should be shown for the active notice.
/// Hidden once the user taps the bell for the current message ID.
final noticeBoardBellVisibleProvider = Provider<bool>((ref) {
  final notice = ref.watch(noticeBoardProvider).asData?.value;
  if (notice == null || !notice.bell) return false;

  final sessionSeen = ref.watch(_noticeBoardSessionSeenProvider);
  if (sessionSeen == notice.id) return false;

  final prefs = ref.watch(prefsServiceProvider).asData?.value;
  if (prefs == null) return false;
  final persistedSeen = prefs.getString(PrefKeys.noticeBoardSeenId);
  return persistedSeen != notice.id;
});

/// Marks the given Notice Board message ID as seen so the bell hides.
Future<void> markNoticeBoardSeen(WidgetRef ref, String id) async {
  ref.read(_noticeBoardSessionSeenProvider.notifier).markSeen(id);
  final prefs = await ref.read(prefsServiceProvider.future);
  await prefs.setString(PrefKeys.noticeBoardSeenId, id);
}
