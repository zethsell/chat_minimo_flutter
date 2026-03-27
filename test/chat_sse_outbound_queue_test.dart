import 'package:chat_minimo_flutter/chat_sse_outbound_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    ChatSseOutboundQueue.drain();
  });

  test('drain retorna ordem FIFO', () {
    ChatSseOutboundQueue.enqueue(_msg('1'));
    ChatSseOutboundQueue.enqueue(_msg('2'));
    final batch = ChatSseOutboundQueue.drain();
    expect(batch.map((e) => e.msgId).toList(), ['1', '2']);
  });

  test('drain esvazia a fila', () {
    ChatSseOutboundQueue.enqueue(_msg('a'));
    expect(ChatSseOutboundQueue.drain(), hasLength(1));
    expect(ChatSseOutboundQueue.drain(), isEmpty);
  });
}

PendingChatTextMessage _msg(String id) => PendingChatTextMessage(
      chatId: 'c',
      msgId: id,
      sender: 's',
      receiver: 'r',
      content: 'x',
      timestampMillis: 0,
    );
