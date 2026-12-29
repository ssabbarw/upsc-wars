import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/constants/app_constants.dart';
import '../../../l10n/l10n.dart';
import '../../community/providers/community_providers.dart';
import '../../community/providers/user_block_providers.dart';
import '../../home/providers/auth_providers.dart';
import '../data/realtime_chat_service.dart';
import '../domain/chat_service.dart';
import '../domain/entities/chat_message.dart';
import '../domain/entities/chat_runtime_config.dart';
import '../domain/entities/chat_thread.dart';

const chatEnableUnreadCountKey = 'chat_enable_unread_count';
const chatInitialMessageLimit = 40;
const chatMessagePageSize = 40;
const chatMaxMessageLength = 2000;

typedef ChatPeerProfile = ({String name, String? photoUrl});

final chatServiceProvider = Provider<ChatService>((ref) {
  return RealtimeChatService(FirebaseDatabase.instance);
});

final currentUserEmailProvider = Provider<String?>((ref) {
  return AuthSession.emailOf(
        ref.watch(authStateChangesProvider).asData?.value,
      ) ??
      AuthSession.currentEmail();
});

/// Email used for chat RTDB after a token refresh.
final chatRtdbEmailProvider = FutureProvider<String?>((ref) async {
  ref.watch(authStateChangesProvider);
  final email =
      await AuthSession.refreshTokenEmail() ?? AuthSession.currentEmail();
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (email != null && email.isNotEmpty && uid != null && uid.isNotEmpty) {
    try {
      await ref.read(chatServiceProvider).syncAuthEmail(uid: uid, email: email);
    } catch (e, st) {
      debugPrint('chatRtdbEmailProvider.syncAuthEmail: $e');
      debugPrintStack(stackTrace: st);
    }
  }
  return email;
});

class ChatRuntimeConfigNotifier extends AsyncNotifier<ChatRuntimeConfig> {
  @override
  Future<ChatRuntimeConfig> build() async {
    return _load();
  }

  Future<ChatRuntimeConfig> _load() async {
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 12),
          minimumFetchInterval: kDebugMode
              ? const Duration(minutes: 1)
              : const Duration(minutes: 15),
        ),
      );
      await rc.setDefaults({chatEnableUnreadCountKey: true});
      await rc.fetchAndActivate();
      return ChatRuntimeConfig(
        enableUnreadCount: rc.getBool(chatEnableUnreadCountKey),
      );
    } catch (_) {
      return ChatRuntimeConfig.defaults;
    }
  }
}

final chatRuntimeConfigProvider =
    AsyncNotifierProvider<ChatRuntimeConfigNotifier, ChatRuntimeConfig>(
      ChatRuntimeConfigNotifier.new,
    );

/// Live listener for the most recent [chatInitialMessageLimit] messages in a thread.
/// Automatically disposes when the user leaves the thread to avoid idle RTDB connections.
final chatMessagesProvider = StreamProvider.family
    .autoDispose<List<ChatMessage>, String>((ref, chatId) {
      final service = ref.watch(chatServiceProvider);
      return service.watchMessages(
        chatId: chatId,
        limit: chatInitialMessageLimit,
      );
    });

final chatThreadsProvider = StreamProvider<List<ChatThread>>((ref) {
  final service = ref.watch(chatServiceProvider);
  final email = ref.watch(currentUserEmailProvider);
  if (email == null) return Stream.value(const <ChatThread>[]);
  return service.watchThreads(currentUserEmail: email);
});

String peerEmailForThread(ChatThread thread, String? me) {
  final mine = (me ?? '').trim().toLowerCase();
  for (final email in thread.participantEmails) {
    final n = email.trim().toLowerCase();
    if (n.isNotEmpty && n != mine) return n;
  }
  return thread.participantEmails.isEmpty
      ? ''
      : thread.participantEmails.first.trim().toLowerCase();
}

/// Stored profile names and avatars for inbox rows. Never derived from the email local-part.
final chatPeerProfilesProvider = FutureProvider<Map<String, ChatPeerProfile>>((
  ref,
) async {
  final threads = ref.watch(filteredChatThreadsProvider).value ?? const [];
  final me = ref.watch(currentUserEmailProvider);
  final emails = <String>{
    for (final thread in threads) peerEmailForThread(thread, me),
  }..removeWhere((e) => e.isEmpty);
  if (emails.isEmpty) return const {};

  final profiles = <String, ChatPeerProfile>{};
  final recents =
      ref.watch(communityRecentUsersProvider).value?.users ?? const [];
  for (final user in recents) {
    final email = user.email.toLowerCase();
    final name = user.name.trim();
    if (emails.contains(email) && name.isNotEmpty) {
      profiles[email] = (
        name: name,
        photoUrl: AppConstants.customProfilePhotoUrl(user.photoUrl),
      );
    }
  }
  final missing = emails.where((e) => !profiles.containsKey(e)).toSet();
  if (missing.isEmpty) return profiles;
  final fetched = await ref
      .read(communityRepositoryProvider)
      .fetchCommunityUsersByEmails(missing);
  for (final entry in fetched.entries) {
    final name = entry.value.name.trim();
    if (name.isEmpty) continue;
    profiles[entry.key] = (
      name: name,
      photoUrl: AppConstants.customProfilePhotoUrl(entry.value.photoUrl),
    );
  }
  return profiles;
});

List<ChatThread> _threadsHidingBlocked(
  List<ChatThread> threads,
  String? me,
  Set<String> blocked,
) {
  if (me == null || me.isEmpty) return threads;
  return threads.where((t) {
    final peer = peerEmailForThread(t, me);
    if (peer.isEmpty) return true;
    return !blocked.contains(peer);
  }).toList();
}

/// Threads with people you have blocked omitted (inbox, badges).
final filteredChatThreadsProvider = Provider<AsyncValue<List<ChatThread>>>((
  ref,
) {
  final threads = ref.watch(chatThreadsProvider);
  final blockedAsync = ref.watch(blockedUserEmailsProvider);
  final me = ref.watch(currentUserEmailProvider);
  final blocked = blockedAsync.value ?? const <String>{};
  return threads.when(
    loading: () => const AsyncLoading(),
    error: (e, st) => AsyncError(e, st),
    data: (list) => AsyncData(_threadsHidingBlocked(list, me, blocked)),
  );
});

/// True when any non-blocked thread has unread messages (for inbox / nav highlights).
final chatInboxHasUnreadProvider = Provider<bool>((ref) {
  return ref
      .watch(filteredChatThreadsProvider)
      .maybeWhen(
        data: (threads) => threads.any((t) => t.unreadCount > 0),
        orElse: () => false,
      );
});

class ChatComposerNotifier extends Notifier<void> {
  @override
  void build() {}

  Future<String?> _rtdbEmail() async {
    return ref.read(chatRtdbEmailProvider.future);
  }

  String newMessageId(String chatId) {
    return ref.read(chatServiceProvider).newMessageId(chatId);
  }

  Future<void> sendMessage({
    required String chatId,
    required String messageId,
    required String peerEmail,
    required String text,
    bool ensureThreadFirst = false,
  }) async {
    final current = await _rtdbEmail();
    if (current == null || current.isEmpty) {
      throw StateError(appL10n.chatNotSignedIn);
    }
    final blocked =
        ref.read(blockedUserEmailsProvider).value ?? const <String>{};
    if (blocked.contains(peerEmail.toLowerCase().trim())) {
      throw StateError(appL10n.chatBlockedSend);
    }
    final config =
        ref.read(chatRuntimeConfigProvider).value ?? ChatRuntimeConfig.defaults;
    await ref
        .read(chatServiceProvider)
        .sendMessage(
          chatId: chatId,
          messageId: messageId,
          currentUserEmail: current,
          peerEmail: peerEmail,
          text: text,
          config: config,
          ensureThreadFirst: ensureThreadFirst,
        );
  }

  Future<List<ChatMessage>> fetchOlderMessages({
    required String chatId,
    required int endBeforeCreatedAt,
    required Set<String> excludeIds,
    int limit = chatMessagePageSize,
  }) {
    return ref
        .read(chatServiceProvider)
        .fetchOlderMessages(
          chatId: chatId,
          endBeforeCreatedAt: endBeforeCreatedAt,
          excludeIds: excludeIds,
          limit: limit,
        );
  }

  Future<void> markRead(String chatId, {bool onlyIfUnread = false}) async {
    if (onlyIfUnread) {
      final threads = ref.read(chatThreadsProvider).value;
      if (threads != null) {
        final match = threads.where((t) => t.chatId == chatId).firstOrNull;
        if (match == null || match.unreadCount <= 0) return;
      }
    }
    final current = await _rtdbEmail();
    if (current == null || current.isEmpty) return;
    final config =
        ref.read(chatRuntimeConfigProvider).value ?? ChatRuntimeConfig.defaults;
    try {
      await ref
          .read(chatServiceProvider)
          .markThreadRead(
            chatId: chatId,
            currentUserEmail: current,
            config: config,
          );
    } catch (e, st) {
      debugPrint('ChatComposerNotifier.markRead: $e');
      debugPrintStack(stackTrace: st);
    }
  }
}

final chatComposerProvider = NotifierProvider<ChatComposerNotifier, void>(
  ChatComposerNotifier.new,
);
