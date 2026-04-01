import 'package:chat_minimo_flutter/data/dto/json_read.dart';

class HistoricoChatRowDto {
  const HistoricoChatRowDto._(this.raw);

  final JsonObject raw;

  factory HistoricoChatRowDto.decode(JsonObject j) =>
      HistoricoChatRowDto._(j);
}
