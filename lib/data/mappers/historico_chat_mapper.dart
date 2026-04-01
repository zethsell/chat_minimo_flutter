import 'package:chat_minimo_flutter/data/dto/historico_chat_row_dto.dart';
import 'package:chat_minimo_flutter/data/dto/json_read.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_summary.dart';

abstract final class HistoricoChatMapper {
  HistoricoChatMapper._();

  static ChatSummary toSummary(HistoricoChatRowDto dto, String selfUserId) {
    final c = dto.raw;
    final det = JsonRead.childObject(c['detalhes']);

    String? sDet(String k) {
      final d = det;
      if (d == null) return null;
      return JsonRead.string(d[k]);
    }

    String? sRoot(String k) => JsonRead.string(c[k]);

    final chatId = sRoot('id') ?? sRoot('chatId') ?? '';

    final idC = (sDet('idCorreios') ?? sRoot('idCorreios'))?.trim() ?? '';
    final cart = sDet('carteiroId')?.trim();
    var peerId = '';
    if (idC.isNotEmpty && idC != selfUserId) {
      peerId = idC;
    } else if (cart != null && cart.isNotEmpty && cart != selfUserId) {
      peerId = cart;
    } else if (idC.isNotEmpty) {
      peerId = idC;
    } else if (cart != null && cart.isNotEmpty) {
      peerId = cart;
    }

    var nomeCliente = (sDet('nomeCliente') ??
            sDet('nomeCidadao') ??
            sRoot('nomeCliente'))
        ?.trim() ??
        '';
    if (nomeCliente.isEmpty) nomeCliente = peerId;
    if (nomeCliente.isEmpty && chatId.length >= 8) {
      nomeCliente = chatId.substring(0, 8);
    } else if (nomeCliente.isEmpty) {
      nomeCliente = chatId;
    }

    var preview = pickPreview(c, det, selfUserId);
    if (preview.isEmpty) preview = ' ';

    final lastMillis = _lastMillis(c);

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

    var status = sRoot('status') ?? '';
    if (status.isEmpty) status = 'ABERTO';

    return ChatSummary(
      id: chatId,
      peerLabel: nomeCliente.isNotEmpty ? nomeCliente : (peerId.isNotEmpty ? peerId : 'Chat'),
      preview: preview,
      lastMillis: lastMillis,
      unread: unread,
      status: status,
    );
  }

  static int _lastMillis(JsonObject c) {
    final a = c['lastMessageMillis'];
    if (a is num) return a.toInt();
    if (a != null) {
      final p = int.tryParse(a.toString());
      if (p != null) return p;
    }
    final b = c['lastMillis'];
    if (b is num) return b.toInt();
    if (b != null) return int.tryParse(b.toString()) ?? 0;
    return JsonRead.intFromHistorico(c, 'lastMessageMillis', 'lastMessageMillis');
  }

  static String pickPreview(
    JsonObject c,
    JsonObject? det,
    String selfUserId,
  ) {
    String fromDet(String k) {
      final d = det;
      if (d == null) return '';
      return JsonRead.string(d[k]) ?? '';
    }

    var preview = JsonRead.string(c['lastInboundFromCarteiro']) ?? '';
    if (preview.isEmpty) {
      final sender = JsonRead.string(c['lastMessageSender']);
      final last = JsonRead.string(c['lastMessage']) ?? '';
      if (sender != null &&
          sender.isNotEmpty &&
          sender != selfUserId &&
          last.isNotEmpty) {
        preview = last;
      }
    }
    if (preview.isEmpty) {
      preview = JsonRead.string(c['lastMessage']) ?? '';
    }
    if (preview.isEmpty) preview = fromDet('lastMessageBody');
    if (preview.isEmpty) preview = fromDet('lastMessagePreview');
    return preview;
  }
}
