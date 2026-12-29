class ChatRuntimeConfig {
  const ChatRuntimeConfig({required this.enableUnreadCount});

  final bool enableUnreadCount;

  static const defaults = ChatRuntimeConfig(enableUnreadCount: true);
}
