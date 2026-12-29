import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../../../core/admin_dashboard/admin_dashboard_service.dart';
import '../domain/chat_ids.dart';
import '../domain/chat_service.dart';
import '../domain/entities/chat_message.dart';
import '../domain/entities/chat_runtime_config.dart';
import '../domain/entities/chat_thread.dart';

class RealtimeChatService implements ChatService {
  RealtimeChatService(this._db);

  final FirebaseDatabase _db;

  @override
  Stream<List<ChatMessage>> watchMessages({
    required String chatId,
    required int limit,
  }) {
    final query = _db
        .ref('chatMessages/$chatId')
        .orderByChild('createdAt')
        .limitToLast(limit);
    return query.onValue.map((event) => _messagesFromSnapshot(chatId, event.snapshot));
  }

  @override
  Future<List<ChatMessage>> fetchOlderMessages({
    required String chatId,
    required int endBeforeCreatedAt,
    required Set<String> excludeIds,
    required int limit,
  }) async {
    final query = _db
        .ref('chatMessages/$chatId')
        .orderByChild('createdAt')
        .endAt(endBeforeCreatedAt)
        .limitToLast(limit + excludeIds.length.clamp(0, 20) + 1);
    final snapshot = await query.get();
    final list = _messagesFromSnapshot(chatId, snapshot)
        .where((m) => !excludeIds.contains(m.id))
        .toList();
    if (list.length > limit) {
      return list.sublist(list.length - limit);
    }
    return list;
  }

  @override
  Stream<List<ChatThread>> watchThreads({required String currentUserEmail}) {
    final inboxKey = ChatIds.rulesEmailKey(currentUserEmail);
    final ref = _db.ref('userChats/$inboxKey');
    return ref.onValue.map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return const <ChatThread>[];
      final threads = <ChatThread>[];
      raw.forEach((key, value) {
        if (value is! Map) return;
        final map = Map<Object?, Object?>.from(value);
        final participants = _emailsFrom(map['participantEmails']);
        final text = (map['lastMessageText'] ?? '').toString();
        threads.add(
          ChatThread(
            chatId: key.toString(),
            participantEmails: participants,
            lastMessageText: text.isEmpty ? null : text,
            lastMessageAt: (map['lastMessageAt'] as num?)?.toInt(),
            updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
            unreadCount: (map['unread'] as num?)?.toInt() ?? 0,
          ),
        );
      });
      threads.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return threads;
    });
  }

  @override
  Future<void> syncAuthEmail({
    required String uid,
    required String email,
  }) async {
    final trimmed = email.trim().toLowerCase();
    if (uid.isEmpty || trimmed.isEmpty) return;
    await _db.ref('userEmails/$uid').set(trimmed);
  }

  @override
  String newMessageId(String chatId) {
    final key = _db.ref('chatMessages/$chatId').push().key;
    if (key != null && key.isNotEmpty) return key;
    return 'm_${DateTime.now().microsecondsSinceEpoch}';
  }

  Future<void> _ensureThreadParticipants({
    required String chatId,
    required String current,
    required String peer,
  }) async {
    final participants = [current, peer]..sort();
    await _db.ref('chatThreads/$chatId').update({
      'participantEmails': participants,
      'participants/${ChatIds.emailKey(current)}': true,
      'participants/${ChatIds.emailKey(peer)}': true,
    });
  }

  @override
  Future<void> sendMessage({
    required String chatId,
    required String messageId,
    required String currentUserEmail,
    required String peerEmail,
    required String text,
    required ChatRuntimeConfig config,
    bool ensureThreadFirst = false,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final current = currentUserEmail.trim().toLowerCase();
    final peer = peerEmail.trim().toLowerCase();
    if (current.isEmpty || peer.isEmpty || current == peer) return;

    final participants = [current, peer]..sort();
    final currentKey = ChatIds.emailKey(current);
    final peerKey = ChatIds.emailKey(peer);
    final currentInbox = ChatIds.rulesEmailKey(current);
    final peerInbox = ChatIds.rulesEmailKey(peer);
    final now = ServerValue.timestamp;

    // On a brand-new thread, RTDB rules check pre-write `root.child('chatThreads/...')`
    // across top-level paths, so create the thread participants node once first.
    if (ensureThreadFirst) {
      await _ensureThreadParticipants(
        chatId: chatId,
        current: current,
        peer: peer,
      );
    }

    final updates = <String, Object?>{
      'chatThreads/$chatId/participantEmails': participants,
      'chatThreads/$chatId/participants/$currentKey': true,
      'chatThreads/$chatId/participants/$peerKey': true,
      'chatThreads/$chatId/lastMessageText': trimmed,
      'chatThreads/$chatId/lastMessageBy': current,
      'chatThreads/$chatId/lastMessageAt': now,
      'chatThreads/$chatId/updatedAt': now,
      if (config.enableUnreadCount) ...{
        'chatThreads/$chatId/unread/$peerKey': ServerValue.increment(1),
        'chatThreads/$chatId/unread/$currentKey': 0,
      },
      'chatMessages/$chatId/$messageId': {
        'senderEmail': current,
        'text': trimmed,
        'createdAt': now,
      },
      'userChats/$currentInbox/$chatId/participantEmails': participants,
      'userChats/$currentInbox/$chatId/lastMessageText': trimmed,
      'userChats/$currentInbox/$chatId/lastMessageAt': now,
      'userChats/$currentInbox/$chatId/updatedAt': now,
      'userChats/$currentInbox/$chatId/unread': 0,
      'userChats/$peerInbox/$chatId/participantEmails': participants,
      'userChats/$peerInbox/$chatId/lastMessageText': trimmed,
      'userChats/$peerInbox/$chatId/lastMessageAt': now,
      'userChats/$peerInbox/$chatId/updatedAt': now,
      'userChats/$peerInbox/$chatId/unread': config.enableUnreadCount
          ? ServerValue.increment(1)
          : 0,
    };

    try {
      await _db.ref().update(updates);
    } on FirebaseException catch (e) {
      // If our local thread cache didn't know this thread is new yet, create
      // the participants node once and retry the single atomic multi-path update.
      if (!ensureThreadFirst && e.code == 'permission-denied') {
        await _ensureThreadParticipants(
          chatId: chatId,
          current: current,
          peer: peer,
        );
        await _db.ref().update(updates);
      } else {
        rethrow;
      }
    }

    unawaited(AdminDashboardWriterService().recordChatEngagement());
  }

  @override
  Future<void> markThreadRead({
    required String chatId,
    required String currentUserEmail,
    required ChatRuntimeConfig config,
  }) async {
    if (!config.enableUnreadCount) return;
    final key = ChatIds.emailKey(currentUserEmail);
    final inboxKey = ChatIds.rulesEmailKey(currentUserEmail);
    await _db.ref().update({
      'chatThreads/$chatId/unread/$key': 0,
      'userChats/$inboxKey/$chatId/unread': 0,
    });
  }
}

List<ChatMessage> _messagesFromSnapshot(String chatId, DataSnapshot snapshot) {
  final raw = snapshot.value;
  if (raw is! Map) return const <ChatMessage>[];
  final list = <ChatMessage>[];
  raw.forEach((key, value) {
    if (value is! Map) return;
    final map = Map<Object?, Object?>.from(value);
    list.add(
      ChatMessage(
        id: key.toString(),
        chatId: chatId,
        senderEmail: (map['senderEmail'] ?? '').toString(),
        text: (map['text'] ?? '').toString(),
        createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
      ),
    );
  });
  list.sort((a, b) {
    final byTime = a.createdAt.compareTo(b.createdAt);
    if (byTime != 0) return byTime;
    return a.id.compareTo(b.id);
  });
  return list;
}

List<String> _emailsFrom(Object? raw) {
  final emails = <String>[];
  if (raw is List) {
    for (final item in raw) {
      final email = item?.toString().trim() ?? '';
      if (email.isNotEmpty) emails.add(email);
    }
  } else if (raw is Map) {
    final keys = raw.keys.map((k) => k.toString()).toList()..sort();
    for (final key in keys) {
      final email = raw[key]?.toString().trim() ?? '';
      if (email.isNotEmpty) emails.add(email);
    }
  }
  return emails;
}
