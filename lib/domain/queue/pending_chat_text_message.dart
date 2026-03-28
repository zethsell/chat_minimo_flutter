/// Texto pendente quando o POST REST falha (reenvio após reconexão SSE).
class PendingChatTextMessage {
  PendingChatTextMessage({
    required this.chatId,
    required this.msgId,
    required this.sender,
    required this.receiver,
    required this.content,
    required this.timestampMillis,
  });

  final String chatId;
  final String msgId;
  final String sender;
  final String receiver;
  final String content;
  final int timestampMillis;
}
