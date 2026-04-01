import 'dart:async';

import 'package:chat_minimo_flutter/domain/entities/chat_detail.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_inbox_tab.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';
import 'package:chat_minimo_flutter/domain/events/realtime_events.dart';
import 'package:chat_minimo_flutter/domain/repositories/chat_repository.dart';
import 'package:chat_minimo_flutter/presentation/chat_list/chat_list_view_state.dart';
import 'package:flutter/foundation.dart';
import 'package:rxdart/rxdart.dart';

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

  Stream<ChatListViewState> get state$ => _state.stream;

  ChatListViewState get current => _state.value;

  final List<ChatDetail> _rows = [];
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
        rows: List<ChatDetail>.unmodifiable(_rows),
      ),
    );
  }

  void _applyActiveChatUnreadAfterReload() {
    final id = _activeChatId;
    if (id == null) return;
    final i = _rows.indexWhere((r) => r.chatId == id);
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

  void setActiveChatId(String? chatId) {
    final trimmed = chatId?.trim();
    final next = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    final prev = _activeChatId;
    _activeChatId = next;
    var touched = false;
    if (next != null) {
      final i = _rows.indexWhere((r) => r.chatId == next);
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

  void applyChatUpdate(RealtimeChatUpdate ev) {
    final chatId = ev.chatId;
    if (chatId.isEmpty) return;

    final previewRaw = ev.previewForCitizenInbox;
    final lm = ev.lastMessageMillis;
    final stOpt = ev.statusOverride;
    final unreadNew = ev.unreadForSelf;

    final i = _rows.indexWhere((r) => r.chatId == chatId);
    final isActive = chatId == _activeChatId;
    if (i >= 0) {
      final cur = _rows[i];
      final mergedUnread = isActive ? 0 : (unreadNew ?? cur.unread);
      final peerRaw = ev.peerLabel;
      _rows[i] = cur.copyWith(
        lastMessage: previewRaw.isNotEmpty ? previewRaw : cur.lastMessage,
        lastMillis: lm > 0 ? lm : cur.lastMillis,
        unread: mergedUnread,
        status: stOpt ?? cur.status,
        nomeCliente: (peerRaw != null && peerRaw.isNotEmpty)
            ? peerRaw
            : cur.nomeCliente,
      );
      final row = _rows.removeAt(i);
      _rows.insert(0, row);
    } else {
      final peerRaw = ev.peerLabel;
      final nome = (peerRaw != null && peerRaw.isNotEmpty) ? peerRaw : receiverId;
      _rows.insert(
        0,
        ChatDetail(
          chatId: chatId,
          idCorreios: receiverId,
          nomeCliente: nome,
          nomeCarteiro: '',
          clientAvatar: null,
          codigosObjetos: const [],
          lastMessage: previewRaw.isEmpty ? ' ' : previewRaw,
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

  void applyIncomingChatMessage(ChatMessage m) {
    final chatId = m.chatId;
    if (chatId.isEmpty) return;

    var lastMessage = m.content;
    if (lastMessage.length > 80) {
      lastMessage = '${lastMessage.substring(0, 80)}...';
    }

    final lm = m.timestampMillis;
    final sender = m.sender;
    final fromPeer = sender.isNotEmpty && sender != userId;
    final viewingThisChat = chatId == _activeChatId;
    final bumpUnread = fromPeer && !viewingThisChat;

    final i = _rows.indexWhere((r) => r.chatId == chatId);
    if (i >= 0) {
      final cur = _rows[i];
      _rows[i] = cur.copyWith(
        lastMessage: lastMessage.isNotEmpty ? lastMessage : cur.lastMessage,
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
        ChatDetail(
          chatId: chatId,
          idCorreios: receiverId,
          nomeCliente: receiverId,
          nomeCarteiro: '',
          clientAvatar: null,
          codigosObjetos: const [],
          lastMessage: lastMessage.isEmpty ? ' ' : lastMessage,
          lastMillis: lm,
          unread: bumpUnread ? 1 : 0,
          status: 'ABERTO',
        ),
      );
    }
    _push();
  }

  void applyChatStatusChanged(RealtimeChatStatusChanged ev) {
    final chatId = ev.chatId;
    if (chatId.isEmpty) return;
    final st = ev.newStatus;
    if (st.isEmpty) return;
    final i = _rows.indexWhere((r) => r.chatId == chatId);
    if (i >= 0) {
      _rows[i] = _rows[i].copyWith(status: st);
      _push();
    }
  }

  List<ChatDetail> filtered(ChatInboxTab tab) {
    final out = _rows
        .where((r) => ChatStatusBuckets.matchesTab(r.status, tab))
        .toList();
    out.sort((a, b) => b.lastMillis.compareTo(a.lastMillis));
    return out;
  }

  int countForTab(ChatInboxTab tab) =>
      _rows.where((r) => ChatStatusBuckets.matchesTab(r.status, tab)).length;

  void dispose() {
    _canonicalHistoricoDebounce?.cancel();
    _state.close();
  }
}
