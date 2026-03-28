import 'package:chat_minimo_flutter/data/dto/json_read.dart';

/// Payload SSE/API com `type` chatUpdate (ou equivalente sem tipo explícito no router).
class ChatUpdateEventDto {
  const ChatUpdateEventDto({
    required this.raw,
    required this.chatId,
    required this.canonical,
    required this.lastMessageMillis,
    this.lastInboundFromCarteiro,
    this.lastMessageSender,
    this.lastMessage,
    this.lastMessageBody,
    this.lastMessagePreview,
    this.unreadCount,
    this.chatStatus,
    this.status,
    this.peer,
  });

  final JsonObject raw;
  final String chatId;
  final bool canonical;
  final int lastMessageMillis;
  final String? lastInboundFromCarteiro;
  final String? lastMessageSender;
  final String? lastMessage;
  final String? lastMessageBody;
  final String? lastMessagePreview;
  final JsonObject? unreadCount;
  final String? chatStatus;
  final String? status;
  final String? peer;

  static ChatUpdateEventDto? tryParse(JsonObject j) {
    final chatId = JsonRead.string(j['chatId']);
    if (chatId == null || chatId.isEmpty) return null;
    final lm = j['lastMessageMillis'];
    final lastMillis = lm is num
        ? lm.toInt()
        : (int.tryParse(lm?.toString() ?? '') ?? 0);
    final ucRaw = j['unreadCount'];
    JsonObject? uc;
    if (ucRaw is Map) {
      uc = JsonRead.asObject(ucRaw);
    }
    return ChatUpdateEventDto(
      raw: j,
      chatId: chatId,
      canonical: j['canonical'] == true,
      lastMessageMillis: lastMillis,
      lastInboundFromCarteiro: JsonRead.string(j['lastInboundFromCarteiro']),
      lastMessageSender: JsonRead.string(j['lastMessageSender']),
      lastMessage: JsonRead.string(j['lastMessage']),
      lastMessageBody: JsonRead.string(j['lastMessageBody']),
      lastMessagePreview: JsonRead.string(j['lastMessagePreview']),
      unreadCount: uc,
      chatStatus: JsonRead.string(j['chatStatus']),
      status: JsonRead.string(j['status']),
      peer: JsonRead.string(j['peer']),
    );
  }
}
