import 'package:chat_minimo_flutter/data/dto/json_read.dart';
import 'package:chat_minimo_flutter/data/dto/message_row_dto.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';
import 'package:chat_minimo_flutter/domain/services/message_merge_service.dart';

/// Converte linhas de mensagens REST/SSE em [ChatMessage].
abstract final class MessageRowMapper {
  MessageRowMapper._();

  /// Normaliza tipos heterogéneos da API numa entidade estável.
  static ChatMessage toEntity(MessageRowDto dto) {
    final j = dto.raw;
    final recebida = JsonRead.boolValue(j['recebida']);
    final visualizada = JsonRead.boolValue(j['visualizada']);
    final mid = MessageMergeService.stringId(j['msgId']);
    final oid = MessageMergeService.stringId(j['id']);
    final msgId = mid ?? oid ?? '';
    if (msgId.isEmpty) {
      throw FormatException('Mensagem sem msgId/id', j);
    }
    var ts = JsonRead.intValue(j['timestampMillis']);
    if (ts == 0 && j['timestamp'] is num) {
      ts = (j['timestamp'] as num).toInt();
    }
    final chatId = JsonRead.string(j['chatId']) ?? '';
    final sender = JsonRead.string(j['sender']) ?? '';
    final content = JsonRead.string(j['content']) ?? '';
    return ChatMessage(
      msgId: msgId,
      serverId: oid,
      chatId: chatId,
      sender: sender,
      content: content,
      timestampMillis: ts,
      recebida: recebida,
      visualizada: visualizada,
    );
  }

  /// Mensagem “linha de conversa” em SSE sem envelope `chatUpdate` (quando aplicável).
  static ChatMessage? tryIncomingLine(JsonObject j) {
    final chatId = JsonRead.string(j['chatId']);
    if (chatId == null || chatId.isEmpty) return null;
    if (!j.containsKey('sender')) return null;
    final sender = JsonRead.string(j['sender']) ?? '';
    final content = JsonRead.string(j['content']) ?? '';
    final mid =
        MessageMergeService.stringId(j['msgId']) ??
            MessageMergeService.stringId(j['id']) ??
            'sse-${JsonRead.intValue(j['timestampMillis'])}-$sender';
    var ts = JsonRead.intValue(j['timestampMillis']);
    if (ts == 0 && j['timestamp'] is num) {
      ts = (j['timestamp'] as num).toInt();
    }
    if (ts == 0) {
      ts = DateTime.now().millisecondsSinceEpoch;
    }
    return ChatMessage(
      msgId: mid,
      serverId: MessageMergeService.stringId(j['id']),
      chatId: chatId,
      sender: sender,
      content: content,
      timestampMillis: ts,
      recebida: JsonRead.boolValue(j['recebida']),
      visualizada: JsonRead.boolValue(j['visualizada']),
    );
  }
}
