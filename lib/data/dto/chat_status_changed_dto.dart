import 'package:chat_minimo_flutter/data/dto/json_read.dart';

/// Payload SSE `chatStatusChanged`.
class ChatStatusChangedDto {
  const ChatStatusChangedDto({
    required this.chatId,
    required this.newStatus,
  });

  final String chatId;
  final String newStatus;

  static ChatStatusChangedDto? tryParse(JsonObject j) {
    final chatId = JsonRead.string(j['chatId']);
    if (chatId == null || chatId.isEmpty) return null;
    final ns = JsonRead.string(j['newStatus']) ?? JsonRead.string(j['status']);
    if (ns == null || ns.isEmpty) return null;
    return ChatStatusChangedDto(chatId: chatId, newStatus: ns);
  }
}
