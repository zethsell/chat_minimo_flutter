import 'dart:async';

import 'package:chat_minimo_flutter/chat_history_api.dart';
import 'package:chat_minimo_flutter/chat_models.dart';
import 'package:flutter/foundation.dart';

/// Estado da lista de conversas + merge de eventos WS (ChangeNotifier).
class ChatListNotifier extends ChangeNotifier {
  ChatListNotifier({
    required this.userId,
    required this.receiverId,
    required this.apiBaseUrl,
    required this.codigosObjeto,
  });

  final String userId;
  final String receiverId;
  final String apiBaseUrl;
  final List<String> codigosObjeto;

  final List<ChatSummary> _rows = [];

  List<ChatSummary> get rows => List.unmodifiable(_rows);

  /// Conversa aberta na [ChatPage] — não incrementar unread nem reaplicar contagem do WS para ela.
  String? _activeChatId;

  Timer? _canonicalHistoricoDebounce;
  bool _historicoReloadInProgress = false;

  bool loading = true;
  String? error;

  @override
  void dispose() {
    _canonicalHistoricoDebounce?.cancel();
    super.dispose();
  }

  void _applyActiveChatUnreadAfterReload() {
    final id = _activeChatId;
    if (id == null) return;
    final i = _rows.indexWhere((r) => r.id == id);
    if (i >= 0 && _rows[i].unread != 0) {
      _rows[i] = _rows[i].copyWith(unread: 0);
    }
  }

  /// Após [chatUpdate] canônico da API: re-sincroniza com `POST /chat/historico` (silencioso, debounced).
  void _scheduleHistoricoResyncAfterCanonical() {
    _canonicalHistoricoDebounce?.cancel();
    _canonicalHistoricoDebounce = Timer(const Duration(milliseconds: 450), () {
      _canonicalHistoricoDebounce = null;
      unawaited(load(showSpinner: false));
    });
  }

  void setActiveChatId(String? chatId) {
    final trimmed = chatId?.trim();
    final next = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    final prev = _activeChatId;
    _activeChatId = next;
    var touched = false;
    if (next != null) {
      final i = _rows.indexWhere((r) => r.id == next);
      if (i >= 0 && _rows[i].unread != 0) {
        _rows[i] = _rows[i].copyWith(unread: 0);
        touched = true;
      }
    }
    if (prev != next || touched) {
      notifyListeners();
    }
  }

  /// [showSpinner]: `false` para sync em background (ex.: após `chatUpdate` canônico).
  Future<void> load({bool showSpinner = true}) async {
    if (codigosObjeto.isEmpty) {
      loading = false;
      error = 'Defina codigosObjeto para listar o histórico.';
      notifyListeners();
      return;
    }
    if (_historicoReloadInProgress) return;
    _historicoReloadInProgress = true;
    if (showSpinner) {
      loading = true;
      error = null;
      notifyListeners();
    }
    try {
      final api = ChatHistoryApi(apiBaseUrl: apiBaseUrl);
      final raw = await api.fetchHistoricoChats(
        idCorreios: userId,
        codigosObjeto: codigosObjeto,
      );
      final next =
          raw.map((m) => ChatSummary.fromHistoricoMap(m, userId)).toList();
      next.sort((a, b) => b.lastMillis.compareTo(a.lastMillis));
      _rows
        ..clear()
        ..addAll(next);
      _applyActiveChatUnreadAfterReload();
      error = null;
    } catch (e, st) {
      debugPrint('historico lista: $e\n$st');
      if (showSpinner) {
        error = e.toString();
      }
    } finally {
      _historicoReloadInProgress = false;
      if (showSpinner) {
        loading = false;
      }
      notifyListeners();
    }
  }

  void applyChatUpdate(Map<String, dynamic> ev) {
    final chatId = ev['chatId']?.toString();
    if (chatId == null || chatId.isEmpty) return;

    final canonical = ev['canonical'] == true;
    final previewRaw = previewForCitizenInbox(ev, userId);
    final lm = lastMillisFromEvent(ev);
    final stOpt = optionalStatusFromChatUpdateEvent(ev);
    final unreadNew = unreadForUserFromChatUpdate(
      ev,
      userId,
      canonical: canonical,
    );

    final i = _rows.indexWhere((r) => r.id == chatId);
    final isActive = chatId == _activeChatId;
    if (i >= 0) {
      final cur = _rows[i];
      final mergedUnread = isActive
          ? 0
          : (unreadNew ?? cur.unread);
      _rows[i] = cur.copyWith(
        preview: previewRaw.isNotEmpty ? previewRaw : cur.preview,
        lastMillis: lm > 0 ? lm : cur.lastMillis,
        unread: mergedUnread,
        status: stOpt ?? cur.status,
      );
      final row = _rows.removeAt(i);
      _rows.insert(0, row);
    } else {
      final peerRaw = ev['peer']?.toString();
      _rows.insert(
        0,
        ChatSummary(
          id: chatId,
          peerLabel:
              (peerRaw != null && peerRaw.isNotEmpty) ? peerRaw : receiverId,
          preview: previewRaw.isEmpty ? ' ' : previewRaw,
          lastMillis: lm,
          unread: isActive ? 0 : (unreadNew ?? 0),
          status: stOpt ?? 'ABERTO',
        ),
      );
    }
    notifyListeners();
    if (canonical) {
      _scheduleHistoricoResyncAfterCanonical();
    }
  }

  /// Mensagem de conversa recebida pelo WS (payload completo), quando não há só `chatUpdate`.
  void applyIncomingChatMessage(Map<String, dynamic> m) {
    final chatId = m['chatId']?.toString();
    if (chatId == null || chatId.isEmpty) return;

    final content = m['content']?.toString() ?? '';
    var preview = content;
    if (preview.length > 80) {
      preview = '${preview.substring(0, 80)}...';
    }

    final ts = m['timestampMillis'];
    final ts2 = m['timestamp'];
    final lm = ts is num
        ? ts.toInt()
        : (ts2 is num
            ? ts2.toInt()
            : (int.tryParse(ts?.toString() ?? '') ??
                int.tryParse(ts2?.toString() ?? '') ??
                DateTime.now().millisecondsSinceEpoch));

    final sender = m['sender']?.toString() ?? '';
    final fromPeer = sender.isNotEmpty && sender != userId;
    final viewingThisChat = chatId == _activeChatId;
    final bumpUnread = fromPeer && !viewingThisChat;

    final i = _rows.indexWhere((r) => r.id == chatId);
    if (i >= 0) {
      final cur = _rows[i];
      _rows[i] = cur.copyWith(
        preview: preview.isNotEmpty ? preview : cur.preview,
        lastMillis: lm > 0 ? lm : cur.lastMillis,
        unread: viewingThisChat
            ? 0
            : (bumpUnread ? cur.unread + 1 : cur.unread),
      );
      final row = _rows.removeAt(i);
      _rows.insert(0, row);
    } else {
      _rows.insert(
        0,
        ChatSummary(
          id: chatId,
          peerLabel: receiverId,
          preview: preview.isEmpty ? ' ' : preview,
          lastMillis: lm,
          unread: bumpUnread ? 1 : 0,
          status: 'ABERTO',
        ),
      );
    }
    notifyListeners();
  }

  void applyChatStatusChanged(Map<String, dynamic> ev) {
    final chatId = ev['chatId']?.toString();
    if (chatId == null || chatId.isEmpty) return;
    final st = statusFromChatStatusChangedEvent(ev);
    if (st.isEmpty) return;
    final i = _rows.indexWhere((r) => r.id == chatId);
    if (i >= 0) {
      _rows[i] = _rows[i].copyWith(status: st);
      notifyListeners();
    }
  }

  List<ChatSummary> filtered(ChatInboxTab tab) {
    final out = _rows
        .where((r) => ChatStatusBuckets.matchesTab(r.status, tab))
        .toList();
    out.sort((a, b) => b.lastMillis.compareTo(a.lastMillis));
    return out;
  }

  int countForTab(ChatInboxTab tab) =>
      _rows.where((r) => ChatStatusBuckets.matchesTab(r.status, tab)).length;
}
