/// Abas da lista: **Ativos** (fluxo em andamento) vs **Histórico** (encerrados).
enum ChatInboxTab {
  /// `ABERTO`, `AGUARDANDO` e demais não encerrados (equivalente ao antigo “aberto”).
  ativos,

  /// `RESOLVIDO`, `ARQUIVADO`, `FECHADO` legado (equivalente ao antigo “fechado”).
  historico,
}

/// Agrupa status operacionais v2 nas duas abas do app.
abstract final class ChatStatusBuckets {
  ChatStatusBuckets._();

  static bool isHistorico(String status) {
    final s = status.toUpperCase();
    return s == 'RESOLVIDO' || s == 'ARQUIVADO' || s == 'FECHADO';
  }

  static bool matchesTab(String status, ChatInboxTab tab) {
    final h = isHistorico(status);
    return tab == ChatInboxTab.historico ? h : !h;
  }
}

/// Modelos v2 para lista / eventos WS (millis long, status operacional).
class ChatSummary {
  const ChatSummary({
    required this.id,
    required this.peerLabel,
    required this.preview,
    required this.lastMillis,
    required this.unread,
    required this.status,
  });

  final String id;
  final String peerLabel;
  final String preview;
  final int lastMillis;
  final int unread;
  final String status;

  ChatSummary copyWith({
    String? peerLabel,
    String? preview,
    int? lastMillis,
    int? unread,
    String? status,
  }) {
    return ChatSummary(
      id: id,
      peerLabel: peerLabel ?? this.peerLabel,
      preview: preview ?? this.preview,
      lastMillis: lastMillis ?? this.lastMillis,
      unread: unread ?? this.unread,
      status: status ?? this.status,
    );
  }

  static ChatSummary fromHistoricoMap(
    Map<String, dynamic> c,
    String selfUserId,
  ) {
    String pickString(String k, [String? detKey]) {
      final v = c[k];
      if (v != null && v.toString().isNotEmpty) return v.toString();
      final det = c['detalhes'];
      if (det is Map && detKey != null) {
        final d = det[detKey];
        if (d != null) return d.toString();
      }
      return '';
    }

    int pickInt(String k, [String? detKey]) {
      final v = c[k];
      if (v is num) return v.toInt();
      if (v != null) {
        final p = int.tryParse(v.toString());
        if (p != null) return p;
      }
      final det = c['detalhes'];
      if (det is Map && detKey != null) {
        final d = det[detKey];
        if (d is num) return d.toInt();
      }
      return 0;
    }

    final id = (c['id'] ?? c['chatId'])?.toString() ?? '';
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
      final sender = c['lastMessageSender']?.toString();
      final last = pickString('lastMessage');
      if (sender != null &&
          sender.isNotEmpty &&
          sender != selfUserId &&
          last.isNotEmpty) {
        preview = last;
      }
    }
    if (preview.isEmpty) preview = pickString('lastMessage');
    if (preview.isEmpty) preview = pickString('lastMessageBody', 'lastMessageBody');
    if (preview.isEmpty) {
      preview = pickString('lastMessagePreview', 'lastMessagePreview');
    }
    if (preview.isEmpty) preview = ' ';

    final lastMillis = pickInt('lastMessageMillis', 'lastMessageMillis');

    var unread = 0;
    final uc = c['unreadCount'];
    if (uc is Map) {
      final u = uc[selfUserId];
      if (u is num) {
        unread = u.toInt();
      } else if (u != null) {
        unread = int.tryParse(u.toString()) ?? 0;
      }
    } else if (uc is num) {
      unread = uc.toInt();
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

/// Campos do payload `chatUpdate` (API canônica + router otimista).
String previewFromChatUpdateEvent(Map<String, dynamic> ev) {
  final a = ev['lastMessage']?.toString();
  if (a != null && a.isNotEmpty) return a;
  final b = ev['lastMessageBody']?.toString();
  if (b != null && b.isNotEmpty) return b;
  final c = ev['lastMessagePreview']?.toString();
  if (c != null && c.isNotEmpty) return c;
  return '';
}

/// Inbox do **cidadão**: última mensagem **do carteiro**, não a última da thread.
String previewForCitizenInbox(Map<String, dynamic> ev, String selfUserId) {
  final f = ev['lastInboundFromCarteiro']?.toString();
  if (f != null && f.isNotEmpty) return f;
  final sender = ev['lastMessageSender']?.toString();
  final base = previewFromChatUpdateEvent(ev);
  if (sender != null && sender.isNotEmpty && sender != selfUserId) {
    return base;
  }
  return '';
}

/// Só altera status na lista se o evento trouxer campo explícito (evita sobrescrever com ABERTO no otimista).
String? optionalStatusFromChatUpdateEvent(Map<String, dynamic> ev) {
  final s = ev['chatStatus']?.toString();
  if (s != null && s.isNotEmpty) return s;
  final t = ev['status']?.toString();
  if (t != null && t.isNotEmpty) return t;
  return null;
}

String statusFromChatStatusChangedEvent(Map<String, dynamic> ev) {
  final n = ev['newStatus']?.toString();
  if (n != null && n.isNotEmpty) return n;
  final s = ev['status']?.toString();
  if (s != null && s.isNotEmpty) return s;
  return '';
}

int lastMillisFromEvent(Map<String, dynamic> ev) {
  final lm = ev['lastMessageMillis'];
  if (lm is num) return lm.toInt();
  return int.tryParse(lm?.toString() ?? '') ?? 0;
}

/// D-02: mapa completo no WS; otimista pode vir `{}` — aí não sobrescreve unread local.
int? unreadForUserFromChatUpdate(
  Map<String, dynamic> ev,
  String userId, {
  required bool canonical,
}) {
  final uc = ev['unreadCount'];
  if (uc is! Map) return null;
  if (!canonical && uc.isEmpty) return null;
  final u = uc[userId];
  if (u is num) return u.toInt();
  if (u != null) return int.tryParse(u.toString());
  if (canonical) return 0;
  return null;
}
