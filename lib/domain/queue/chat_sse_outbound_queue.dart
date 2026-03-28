import 'package:chat_minimo_flutter/domain/queue/pending_chat_text_message.dart';

/// Fila processada em [onStreamOpen] do SSE.
abstract final class ChatSseOutboundQueue {
  ChatSseOutboundQueue._();

  static final List<PendingChatTextMessage> _pending = [];

  static void enqueue(PendingChatTextMessage m) => _pending.add(m);

  static List<PendingChatTextMessage> drain() {
    final copy = List<PendingChatTextMessage>.from(_pending);
    _pending.clear();
    return copy;
  }
}
