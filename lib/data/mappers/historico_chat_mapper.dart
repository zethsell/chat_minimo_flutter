import 'package:chat_minimo_flutter/data/dto/historico_chat_row_dto.dart';
import 'package:chat_minimo_flutter/data/dto/json_read.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_detail.dart';
import 'package:chat_minimo_flutter/domain/services/chat_list_preview_formatter.dart';

abstract final class HistoricoChatMapper {
  HistoricoChatMapper._();

  static ChatDetail toChatDetail(HistoricoChatRowDto dto, String myUserId) {
    final c = dto.raw;
    final det = JsonRead.childObject(c['detalhes']);

    String? sDet(String k) {
      final d = det;
      if (d == null) return null;
      return JsonRead.string(d[k]);
    }

    String? sRoot(String k) => JsonRead.string(c[k]);

    final chatId = sRoot('id') ?? sRoot('chatId') ?? '';
    var status = sRoot('status') ?? '';
    if (status.isEmpty) status = 'ABERTO';

    final lastMillis = _lastMillis(c);

    final lastInboundCitizen = JsonRead.string(c['lastInboundFromCitizen']) ?? '';
    final lastSender = JsonRead.string(c['lastMessageSender']);
    final lastRaw = JsonRead.string(c['lastMessage']) ?? '';
    final lastMsg = ChatListPreviewFormatter.previewFromHistoricoRow(
      lastInboundFromCitizen: lastInboundCitizen,
      lastMessageSender: lastSender,
      lastMessage: lastRaw,
      myUserId: myUserId,
    );

    final unread = _unreadForUser(c['unreadCount'], myUserId);

    final idC = (sDet('idCorreios') ?? sRoot('idCorreios'))?.trim() ?? '';
    final cart = sDet('carteiroId')?.trim();
    var idCorreios = '';
    if (idC.isNotEmpty && idC != myUserId) {
      idCorreios = idC;
    } else if (cart != null && cart.isNotEmpty && cart != myUserId) {
      idCorreios = cart;
    } else if (idC.isNotEmpty) {
      idCorreios = idC;
    } else if (cart != null && cart.isNotEmpty) {
      idCorreios = cart;
    }

    var nomeCliente = (sDet('nomeCliente') ??
            sDet('nomeCidadao') ??
            sRoot('nomeCliente'))
        ?.trim() ??
        '';
    if (nomeCliente.isEmpty) nomeCliente = idCorreios;
    if (nomeCliente.isEmpty) {
      nomeCliente =
          chatId.length >= 8 ? chatId.substring(0, 8) : chatId;
    }

    var nomeCarteiro = (sDet('nomeCarteiro') ?? sRoot('nomeCarteiro'))?.trim() ?? '';
    if (nomeCarteiro.isEmpty && cart != null) nomeCarteiro = cart;

    final avatar = (sDet('clientAvatar') ??
            sDet('avatarUrl') ??
            sRoot('clientAvatar'))
        ?.trim();
    final clientAvatar = (avatar != null && avatar.isNotEmpty) ? avatar : null;

    final codigos = _codigosList(c, det);

    return ChatDetail(
      chatId: chatId,
      idCorreios: idCorreios,
      nomeCliente: nomeCliente,
      nomeCarteiro: nomeCarteiro,
      clientAvatar: clientAvatar,
      codigosObjetos: codigos,
      lastMessage: lastMsg,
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

  static int _unreadForUser(Object? unreadRaw, String myUserId) {
    if (unreadRaw is! Map) return 0;
    final uc = JsonRead.asObject(unreadRaw);
    final u = uc[myUserId];
    if (u is num) return u.toInt();
    if (u != null) return int.tryParse(u.toString()) ?? 0;
    return 0;
  }

  static List<String> _codigosList(JsonObject c, JsonObject? det) {
    List<String> parse(Object? v) {
      if (v is! List) return [];
      return v
          .map((e) => e?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }

    final fromRootObj = parse(c['codigosObjetos']);
    if (fromRootObj.isNotEmpty) return fromRootObj;
    final fromRoot = parse(c['codigosObjeto']);
    if (fromRoot.isNotEmpty) return fromRoot;
    if (det != null) return parse(det['codigosObjeto']);
    return [];
  }
}
