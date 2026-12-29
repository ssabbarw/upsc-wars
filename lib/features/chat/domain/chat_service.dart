import 'entities/chat_message.dart';
import 'entities/chat_runtime_config.dart';
import 'entities/chat_thread.dart';

abstract class ChatService {
  Stream<List<ChatMessage>> watchMessages({
    required String chatId,
    required int limit,
  });

  Future<List<ChatMessage>> fetchOlderMessages({
    required String chatId,
    required int endBeforeCreatedAt,
    required Set<String> excludeIds,
    required int limit,
  });

  Stream<List<ChatThread>> watchThreads({required String currentUserEmail});

  Future<void> syncAuthEmail({required String uid, required String email});

  String newMessageId(String chatId);

  Future<void> sendMessage({
    required String chatId,
    required String messageId,
    required String currentUserEmail,
    required String peerEmail,
    required String text,
    required ChatRuntimeConfig config,
    bool ensureThreadFirst = false,
  });

  Future<void> markThreadRead({
    required String chatId,
    required String currentUserEmail,
    required ChatRuntimeConfig config,
  });
}
