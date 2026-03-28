import 'package:chat_minimo_flutter/data/dto/json_read.dart';

/// Payload SSE `messagestatus`.
class MessageStatusEventDto {
  const MessageStatusEventDto({
    this.chatId,
    this.msgId,
    this.deliveryStatus,
    this.recebida = false,
    this.visualizada = false,
  });

  final String? chatId;
  final String? msgId;
  final String? deliveryStatus;
  final bool recebida;
  final bool visualizada;

  factory MessageStatusEventDto.fromJson(JsonObject j) {
    return MessageStatusEventDto(
      chatId: JsonRead.string(j['chatId']),
      msgId: JsonRead.string(j['msgId']),
      deliveryStatus: JsonRead.string(j['deliveryStatus']),
      recebida: JsonRead.boolValue(j['recebida']),
      visualizada: JsonRead.boolValue(j['visualizada']),
    );
  }
}
