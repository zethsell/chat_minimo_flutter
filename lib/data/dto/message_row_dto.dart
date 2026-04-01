import 'package:chat_minimo_flutter/data/dto/json_read.dart';

class MessageRowDto {
  const MessageRowDto._(this.raw);

  final JsonObject raw;

  factory MessageRowDto.decode(JsonObject j) => MessageRowDto._(j);
}
