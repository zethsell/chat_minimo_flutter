import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_detail.dart';

abstract class ChatRepository {
  Future<List<ChatDetail>> fetchHistoricoChats({
    required String idCorreios,
    required List<String> codigosObjeto,
  });

  Future<void> markAllRead({
    required String chatId,
    required String userId,
  });

  Future<List<ChatMessage>> fetchMessages(
    String chatId, {
    int? since,
    int? size,
  });

  Future<bool> postChatMessage({
    required String chatId,
    required String msgId,
    required String sender,
    required String receiver,
    required String content,
    required int timestampMillis,
  });

  Future<void> postDeliveryStatus({
    required String chatId,
    required String msgId,
    required String deliveryStatus,
    required String targetUserId,
  });
}
