import 'package:chat_minimo_flutter/data/dto/json_read.dart';

/// Linha de `POST /chat/historico` antes do mapeamento para [ChatSummary].
class HistoricoChatRowDto {
  const HistoricoChatRowDto._(this.raw);

  final JsonObject raw;

  factory HistoricoChatRowDto.decode(JsonObject j) =>
      HistoricoChatRowDto._(j);
}
