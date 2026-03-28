/// Mensagem na thread de chat (domínio).
class ChatMessage {
  const ChatMessage({
    required this.msgId,
    this.serverId,
    required this.chatId,
    required this.sender,
    required this.content,
    required this.timestampMillis,
    this.recebida = false,
    this.visualizada = false,
  });

  final String msgId;
  final String? serverId;
  final String chatId;
  final String sender;
  final String content;
  final int timestampMillis;
  final bool recebida;
  final bool visualizada;

  ChatMessage copyWith({
    String? msgId,
    String? serverId,
    String? chatId,
    String? sender,
    String? content,
    int? timestampMillis,
    bool? recebida,
    bool? visualizada,
  }) {
    return ChatMessage(
      msgId: msgId ?? this.msgId,
      serverId: serverId ?? this.serverId,
      chatId: chatId ?? this.chatId,
      sender: sender ?? this.sender,
      content: content ?? this.content,
      timestampMillis: timestampMillis ?? this.timestampMillis,
      recebida: recebida ?? this.recebida,
      visualizada: visualizada ?? this.visualizada,
    );
  }
}
