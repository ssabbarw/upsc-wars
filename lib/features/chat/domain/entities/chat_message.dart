enum ChatMessageDeliveryStatus { sent, sending, failed }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.chatId,
    required this.senderEmail,
    required this.text,
    required this.createdAt,
    this.deliveryStatus = ChatMessageDeliveryStatus.sent,
  });

  final String id;
  final String chatId;
  final String senderEmail;
  final String text;
  final int createdAt;
  final ChatMessageDeliveryStatus deliveryStatus;

  ChatMessage copyWith({
    ChatMessageDeliveryStatus? deliveryStatus,
    int? createdAt,
  }) {
    return ChatMessage(
      id: id,
      chatId: chatId,
      senderEmail: senderEmail,
      text: text,
      createdAt: createdAt ?? this.createdAt,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
    );
  }
}
