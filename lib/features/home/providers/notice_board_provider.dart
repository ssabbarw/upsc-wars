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

/// Parsed document from `notice_board/{id}`.
final class NoticeBoardMessage {
  const NoticeBoardMessage({
    required this.id,
    required this.html,
    required this.title,
    required this.type,
    this.link,
    this.ctaLabel,
    this.bell = false,
  });

  static const defaultTitle = 'Notice Board';

  final String id;
  final String html;
  final String title;
  final NoticeBoardType type;
  final String? link;
  final String? ctaLabel;
  final bool bell;

  Uri? get parsedLinkUri {
    final raw = link?.trim() ?? '';
    if (raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      return null;
    }
    return uri;
  }

  bool get hasCta => switch (type) {
    NoticeBoardType.message => false,
    NoticeBoardType.link => parsedLinkUri != null,
    NoticeBoardType.review => true,
  };

  String get effectiveCtaLabel {
    final custom = ctaLabel?.trim() ?? '';
    if (custom.isNotEmpty) return custom;
    return switch (type) {
      NoticeBoardType.message => '',
      NoticeBoardType.link => 'Open',
      NoticeBoardType.review => 'Rate App',
    };
  }

  static NoticeBoardMessage? fromFirestore(
    String id,
    Map<String, dynamic>? data,
  ) {
    if (data == null) return null;
    final rawHtml = data['html'];
    final html = rawHtml is String ? rawHtml.trim() : '';
    if (html.isEmpty) return null;

    final rawTitle = data['title'];
    final title = rawTitle is String && rawTitle.trim().isNotEmpty
        ? rawTitle.trim()
        : defaultTitle;

    final rawType = data['type'];
    final typeStr = rawType is String ? rawType.trim().toLowerCase() : '';
    final type = switch (typeStr) {
      'link' => NoticeBoardType.link,
      'review' => NoticeBoardType.review,
      _ => NoticeBoardType.message,
    };

    final rawLink = data['link'];
    final link = rawLink is String && rawLink.trim().isNotEmpty
        ? rawLink.trim()
        : null;

    final rawCtaLabel = data['cta_label'];
    final ctaLabel = rawCtaLabel is String && rawCtaLabel.trim().isNotEmpty
        ? rawCtaLabel.trim()
        : null;

    final bell = data['bell'] == true;

    return NoticeBoardMessage(
      id: id,
      html: html,
      title: title,
      type: type,
      link: link,
      ctaLabel: ctaLabel,
      bell: bell,
    );
  }
}

/// Active Notice Board message, or `null` when Remote Config has no ID
/// (or `"0"`) or the Firestore document is missing/empty.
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
