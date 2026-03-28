import 'dart:async';

import 'package:chat_minimo_flutter/domain/entities/chat_inbox_tab.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_summary.dart';
import 'package:chat_minimo_flutter/domain/events/realtime_events.dart';
import 'package:chat_minimo_flutter/domain/repositories/chat_repository.dart';
import 'package:chat_minimo_flutter/presentation/chat_list/chat_list_view_state.dart';
import 'package:flutter/foundation.dart';
import 'package:rxdart/rxdart.dart';

/// Orquestra lista de conversas, REST e eventos SSE (RxDart).
class ChatListController {
  ChatListController({
    required this.userId,
    required this.receiverId,
    required ChatRepository repository,
    required this.codigosObjeto,
  })  : _repository = repository,
        _state = BehaviorSubject.seeded(ChatListViewState.initial());

  final String userId;
  final String receiverId;
  final List<String> codigosObjeto;
  final ChatRepository _repository;

  final BehaviorSubject<ChatListViewState> _state;

  /// Fluxo de estado para [StreamBuilder].
  Stream<ChatListViewState> get state$ => _state.stream;

  /// Último valor emitido (útil como [StreamBuilder.initialData]).
  ChatListViewState get current => _state.value;

  final List<ChatSummary> _rows = [];
  String? _activeChatId;
  Timer? _canonicalHistoricoDebounce;
  bool _historicoReloadInProgress = false;

  bool _loading = true;
  String? _error;

  void _push() {
    if (_state.isClosed) return;
    _state.add(
      ChatListViewState(
        loading: _loading,
        error: _error,
        rows: List<ChatSummary>.unmodifiable(_rows),
      ),
    );
  }

  void _applyActiveChatUnreadAfterReload() {
    final id = _activeChatId;
    if (id == null) return;
    final i = _rows.indexWhere((r) => r.id == id);
    if (i >= 0 && _rows[i].unread != 0) {
      _rows[i] = _rows[i].copyWith(unread: 0);
    }
  }

  void _scheduleHistoricoResyncAfterCanonical() {
    _canonicalHistoricoDebounce?.cancel();
    _canonicalHistoricoDebounce = Timer(
      const Duration(milliseconds: 450),
      () {
        _canonicalHistoricoDebounce = null;
        unawaited(load(showSpinner: false));
      },
    );
  }

  /// Define a conversa em foco (afeta unread e dedupe SSE).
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
      Future.microtask(() {
        if (!_state.isClosed) {
          _push();
        }
      });
    }
  }

  /// Recarrega o histórico a partir do repositório.
  Future<void> load({bool showSpinner = true}) async {
    if (codigosObjeto.isEmpty) {
      _loading = false;
      _error = 'Defina codigosObjeto para listar o histórico.';
      _push();
      return;
    }
    if (_historicoReloadInProgress) return;
    _historicoReloadInProgress = true;
    if (showSpinner) {
      _loading = true;
      _error = null;
      _push();
    }
    try {
      final next = await _repository.fetchHistoricoChats(
        idCorreios: userId,
        codigosObjeto: codigosObjeto,
      );
      next.sort((a, b) => b.lastMillis.compareTo(a.lastMillis));
      _rows
        ..clear()
        ..addAll(next);
      _applyActiveChatUnreadAfterReload();
      _error = null;
    } catch (e, st) {
      debugPrint('historico lista: $e\n$st');
      if (showSpinner) {
        _error = e.toString();
      }
    } finally {
      _historicoReloadInProgress = false;
      if (showSpinner) {
        _loading = false;
      }
      _push();
    }
  }

  /// Aplica evento `chatUpdate` do SSE à lista em memória.
  void applyChatUpdate(RealtimeChatUpdate ev) {
    final chatId = ev.chatId;
    if (chatId.isEmpty) return;

    final previewRaw = ev.previewForCitizenInbox;
    final lm = ev.lastMessageMillis;
    final stOpt = ev.statusOverride;
    final unreadNew = ev.unreadForSelf;

    final i = _rows.indexWhere((r) => r.id == chatId);
    final isActive = chatId == _activeChatId;
    if (i >= 0) {
      final cur = _rows[i];
      final mergedUnread = isActive ? 0 : (unreadNew ?? cur.unread);
      _rows[i] = cur.copyWith(
        preview: previewRaw.isNotEmpty ? previewRaw : cur.preview,
        lastMillis: lm > 0 ? lm : cur.lastMillis,
        unread: mergedUnread,
        status: stOpt ?? cur.status,
      );
      final row = _rows.removeAt(i);
      _rows.insert(0, row);
    } else {
      final peerRaw = ev.peerLabel;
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
    _push();
    if (ev.canonical) {
      _scheduleHistoricoResyncAfterCanonical();
    }
  }

  /// Atualiza lista quando chega payload completo de mensagem pelo SSE.
  void applyIncomingChatMessage(ChatMessage m) {
    final chatId = m.chatId;
    if (chatId.isEmpty) return;

    var preview = m.content;
    if (preview.length > 80) {
      preview = '${preview.substring(0, 80)}...';
    }

    final lm = m.timestampMillis;
    final sender = m.sender;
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
    _push();
  }

  /// Aplica `chatStatusChanged` do SSE.
  void applyChatStatusChanged(RealtimeChatStatusChanged ev) {
    final chatId = ev.chatId;
    if (chatId.isEmpty) return;
    final st = ev.newStatus;
    if (st.isEmpty) return;
    final i = _rows.indexWhere((r) => r.id == chatId);
    if (i >= 0) {
      _rows[i] = _rows[i].copyWith(status: st);
      _push();
    }
  }

  /// Linhas da lista filtradas pela aba (Ativos / Histórico).
  List<ChatSummary> filtered(ChatInboxTab tab) {
    final out = _rows
        .where((r) => ChatStatusBuckets.matchesTab(r.status, tab))
        .toList();
    out.sort((a, b) => b.lastMillis.compareTo(a.lastMillis));
    return out;
  }

  /// Contagem de conversas na aba (para o título do [TabBar]).
  int countForTab(ChatInboxTab tab) =>
      _rows.where((r) => ChatStatusBuckets.matchesTab(r.status, tab)).length;

  /// Fecha o [BehaviorSubject] e cancela debounces.
  void dispose() {
    _canonicalHistoricoDebounce?.cancel();
    _state.close();
  }
}
