import 'dart:convert';

import 'package:chat_minimo_flutter/data/dto/chat_status_changed_dto.dart';
import 'package:chat_minimo_flutter/data/dto/chat_update_event_dto.dart';
import 'package:chat_minimo_flutter/data/dto/json_read.dart';
import 'package:chat_minimo_flutter/data/dto/message_status_event_dto.dart';
import 'package:chat_minimo_flutter/data/mappers/message_row_mapper.dart';
import 'package:chat_minimo_flutter/data/mappers/realtime_event_mapper.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';
import 'package:chat_minimo_flutter/domain/events/realtime_events.dart';

/// Resultado do parse de um bloco `data:` do SSE.
sealed class SseDispatchResult {}

/// Evento sem ação na app (ex.: pong).
final class SseDispatchIgnored extends SseDispatchResult {}

/// `chatUpdate` mapeado.
final class SseDispatchChatUpdate extends SseDispatchResult {
  SseDispatchChatUpdate(this.update);
  final RealtimeChatUpdate update;
}

/// `chatStatusChanged`.
final class SseDispatchChatStatusChanged extends SseDispatchResult {
  SseDispatchChatStatusChanged(this.event);
  final RealtimeChatStatusChanged event;
}

/// `messagestatus`.
final class SseDispatchMessageStatus extends SseDispatchResult {
  SseDispatchMessageStatus(this.event);
  final RealtimeMessageStatus event;
}

/// Linha de mensagem de utilizador (payload completo).
final class SseDispatchChatLine extends SseDispatchResult {
  SseDispatchChatLine(this.message);
  final ChatMessage message;
}

/// JSON não estruturado ou erro de parse — repassar como texto cru.
final class SseDispatchRaw extends SseDispatchResult {
  SseDispatchRaw(this.text);
  final String text;
}

/// Classifica o JSON de um evento SSE.
abstract final class SsePayloadMapper {
  SsePayloadMapper._();

  static bool _lineTypeKnown(JsonObject j, String lowerType) {
    return lowerType == 'pong' ||
        lowerType == 'chatupdate' ||
        lowerType == 'chatstatuschanged' ||
        lowerType == 'messagestatus';
  }

  static bool _looksLikeUserChatLine(JsonObject j) {
    final t = JsonRead.string(j['type'])?.toLowerCase();
    if (t != null && t.isNotEmpty && _lineTypeKnown(j, t)) {
      return false;
    }
    final chatId = JsonRead.string(j['chatId']);
    if (chatId == null || chatId.isEmpty) return false;
    return j.containsKey('sender');
  }

  /// Interpreta o corpo JSON de um evento SSE para callbacks tipados.
  static SseDispatchResult parse(String text, {required String selfUserId}) {
    try {
      final data = jsonDecode(text);
      if (data is! Map) {
        return SseDispatchRaw(text);
      }
      final j = JsonRead.asObject(data);
      final type = JsonRead.string(j['type'])?.toLowerCase() ?? '';
      if (type == 'pong') {
        return SseDispatchIgnored();
      }
      if (type == 'chatupdate') {
        final dto = ChatUpdateEventDto.tryParse(j);
        if (dto != null) {
          return SseDispatchChatUpdate(
            RealtimeEventMapper.toChatUpdate(dto, selfUserId),
          );
        }
      }
      if (type == 'chatstatuschanged') {
        final dto = ChatStatusChangedDto.tryParse(j);
        if (dto != null) {
          final ev = RealtimeEventMapper.toStatusChanged(dto);
          return SseDispatchChatStatusChanged(ev);
        }
      }
      if (type == 'messagestatus') {
        final dto = MessageStatusEventDto.fromJson(j);
        return SseDispatchMessageStatus(
          RealtimeEventMapper.toMessageStatus(dto),
        );
      }
      if (_looksLikeUserChatLine(j)) {
        final msg = MessageRowMapper.tryIncomingLine(j);
        if (msg != null) {
          return SseDispatchChatLine(msg);
        }
      }
    } catch (_) {
      return SseDispatchRaw(text);
    }
    return SseDispatchRaw(text);
  }
}
