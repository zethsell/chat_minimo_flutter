/// Mensagem de texto pendente quando o POST REST falha (modo SSE).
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

class ChatSseOutboundQueue {
  static final List<PendingChatTextMessage> _pending = [];

  static void enqueue(PendingChatTextMessage m) => _pending.add(m);

  static List<PendingChatTextMessage> drain() {
    final copy = List<PendingChatTextMessage>.from(_pending);
    _pending.clear();
    return copy;
  }
}
