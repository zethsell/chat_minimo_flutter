import 'package:chat_minimo_flutter/data/dto/historico_chat_row_dto.dart';
import 'package:chat_minimo_flutter/data/dto/json_read.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_summary.dart';

/// Converte linhas de histórico em entidades de lista.
abstract final class HistoricoChatMapper {
  HistoricoChatMapper._();

  /// Monta [ChatSummary] a partir da linha do `POST /chat/historico` e do utilizador autenticado.
  static ChatSummary toSummary(HistoricoChatRowDto dto, String selfUserId) {
    final c = dto.raw;

    String pickString(String k, [String? detKey]) {
      final v = JsonRead.string(c[k]);
      if (v != null && v.isNotEmpty) return v;
      final det = JsonRead.childObject(c['detalhes']);
      if (det != null && detKey != null) {
        final d = JsonRead.string(det[detKey]);
        if (d != null) return d;
      }
      return '';
    }

    final id =
        JsonRead.string(c['id']) ?? JsonRead.string(c['chatId']) ?? '';
    var peer = pickString('carteiroIdRoot');
    if (peer.isEmpty) peer = pickString('idCorreiosRoot');
    if (peer.isEmpty) peer = 'Chat';

    final parts = c['participants'];
    if (parts is List) {
      for (final p in parts) {
        final s = p?.toString() ?? '';
        if (s.isNotEmpty && s != selfUserId) {
          peer = s;
          break;
        }
      }
    }

    var preview = pickString('lastInboundFromCarteiro');
    if (preview.isEmpty) {
      final sender = JsonRead.string(c['lastMessageSender']);
      final last = pickString('lastMessage');
      if (sender != null &&
          sender.isNotEmpty &&
          sender != selfUserId &&
          last.isNotEmpty) {
        preview = last;
      }
    }
    if (preview.isEmpty) preview = pickString('lastMessage');
    if (preview.isEmpty) {
      preview = pickString('lastMessageBody', 'lastMessageBody');
    }
    if (preview.isEmpty) {
      preview = pickString('lastMessagePreview', 'lastMessagePreview');
    }
    if (preview.isEmpty) preview = ' ';

    final lastMillis =
        JsonRead.intFromHistorico(c, 'lastMessageMillis', 'lastMessageMillis');

    var unread = 0;
    final ucRaw = c['unreadCount'];
    if (ucRaw is Map) {
      final uc = JsonRead.asObject(ucRaw);
      final u = uc[selfUserId];
      if (u is num) {
        unread = u.toInt();
      } else if (u != null) {
        unread = int.tryParse(u.toString()) ?? 0;
      }
    } else if (ucRaw is num) {
      unread = ucRaw.toInt();
    }

    var status = pickString('status');
    if (status.isEmpty) status = 'ABERTO';

    return ChatSummary(
      id: id,
      peerLabel: peer,
      preview: preview,
      lastMillis: lastMillis,
      unread: unread,
      status: status,
    );
  }
}
