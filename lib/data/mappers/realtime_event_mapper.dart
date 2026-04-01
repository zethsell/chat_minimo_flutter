import 'package:chat_minimo_flutter/data/dto/chat_status_changed_dto.dart';
import 'package:chat_minimo_flutter/data/dto/chat_update_event_dto.dart';
import 'package:chat_minimo_flutter/data/dto/message_status_event_dto.dart';
import 'package:chat_minimo_flutter/domain/events/realtime_events.dart';

abstract final class RealtimeEventMapper {
  RealtimeEventMapper._();

  static String previewForCitizenInbox(ChatUpdateEventDto dto, String selfUserId) {
    final f = dto.lastInboundFromCarteiro;
    if (f != null && f.isNotEmpty) return f;
    final sender = dto.lastMessageSender;
    final base = _previewFromFields(dto);
    if (sender != null && sender.isNotEmpty && sender != selfUserId) {
      return base;
    }
    return '';
  }

  static String _previewFromFields(ChatUpdateEventDto dto) {
    final a = dto.lastMessage;
    if (a != null && a.isNotEmpty) return a;
    final b = dto.lastMessageBody;
    if (b != null && b.isNotEmpty) return b;
    final c = dto.lastMessagePreview;
    if (c != null && c.isNotEmpty) return c;
    return '';
  }

  static int? unreadForSelf(
    ChatUpdateEventDto dto,
    String userId, {
    required bool canonical,
  }) {
    final uc = dto.unreadCount;
    if (uc == null) return null;
    if (!canonical && uc.isEmpty) return null;
    final u = uc[userId];
    if (u is num) return u.toInt();
    if (u != null) return int.tryParse(u.toString());
    if (canonical) return 0;
    return null;
  }

  static String? optionalStatus(ChatUpdateEventDto dto) {
    final s = dto.chatStatus;
    if (s != null && s.isNotEmpty) return s;
    final t = dto.status;
    if (t != null && t.isNotEmpty) return t;
    return null;
  }

  static RealtimeChatUpdate toChatUpdate(ChatUpdateEventDto dto, String selfUserId) {
    return RealtimeChatUpdate(
      chatId: dto.chatId,
      canonical: dto.canonical,
      previewForCitizenInbox: previewForCitizenInbox(dto, selfUserId),
      lastMessageMillis: dto.lastMessageMillis,
      statusOverride: optionalStatus(dto),
      unreadForSelf: unreadForSelf(dto, selfUserId, canonical: dto.canonical),
      peerLabel: dto.peer,
    );
  }

  static RealtimeChatStatusChanged toStatusChanged(ChatStatusChangedDto dto) {
    return RealtimeChatStatusChanged(
      chatId: dto.chatId,
      newStatus: dto.newStatus,
    );
  }

  static RealtimeMessageStatus toMessageStatus(MessageStatusEventDto dto) {
    return RealtimeMessageStatus(
      chatId: dto.chatId,
      msgId: dto.msgId,
      deliveryStatus: dto.deliveryStatus ?? '',
      recebida: dto.recebida,
      visualizada: dto.visualizada,
    );
  }
}
