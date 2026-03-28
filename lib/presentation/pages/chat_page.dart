import 'dart:async';
import 'dart:convert';

import 'package:chat_minimo_flutter/data/session/chat_session_cache.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';
import 'package:chat_minimo_flutter/domain/events/realtime_events.dart';
import 'package:chat_minimo_flutter/domain/queue/chat_sse_outbound_queue.dart';
import 'package:chat_minimo_flutter/domain/queue/pending_chat_text_message.dart';
import 'package:chat_minimo_flutter/domain/repositories/chat_repository.dart';
import 'package:chat_minimo_flutter/domain/services/message_merge_service.dart';
import 'package:chat_minimo_flutter/presentation/chat_list/chat_list_controller.dart';
import 'package:chat_minimo_flutter/presentation/realtime/chat_realtime_service.dart';
import 'package:chat_minimo_flutter/presentation/realtime/sse_service.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

/// Ecrã de uma conversa: histórico REST, envio e eventos SSE tipados.
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.userId,
    required this.receiverId,
    required this.repository,
    this.sseBaseUrl = 'http://127.0.0.1:9091',
    this.sessionCookie,
    this.codigosObjeto = const [],
    this.sharedSocket,
    this.listController,
    this.initialChatId,
    this.reattachListSseHandler,
  });

  final String userId;
  final String receiverId;
  final ChatRepository repository;
  final String sseBaseUrl;
  final String? sessionCookie;
  final List<String> codigosObjeto;
  final ChatRealtimeService? sharedSocket;
  final ChatListController? listController;
  final String? initialChatId;
  final VoidCallback? reattachListSseHandler;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  static const _uuid = Uuid();

  late ChatRealtimeService _socket;
  void Function(RealtimeChatUpdate)? _chainedOnChatUpdate;
  void Function(ChatMessage)? _chainedIncomingLine;

  List<ChatMessage> _messages = [];
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  String? _chatId;
  bool _sessionLoading = false;
  String? _sessionError;
  final Set<String> _visualizadaEnviada = {};

  @override
  void initState() {
    super.initState();

    if (widget.sharedSocket != null) {
      _socket = widget.sharedSocket!;
      _chainedOnChatUpdate = _socket.onChatUpdate;
      _socket.onChatUpdate = _onSseChatUpdateChained;
      _chainedIncomingLine = _socket.onIncomingChatLine;
      _socket.onIncomingChatLine = _onIncomingLineChained;
    } else {
      _socket = SseService(
        widget.userId,
        baseUrl: widget.sseBaseUrl,
        sessionCookie: widget.sessionCookie,
      );
      _socket.onChatUpdate = _onSseChatUpdateChained;
      _socket.onIncomingChatLine = _handleIncomingLineForThread;
      _socket.connect();
    }

    _socket.onUnhandledMessage = _onUnhandledSocketMessage;
    _socket.onMessageStatus = _applyStatusUpdate;
    _socket.onStreamOpen = () {
      unawaited(_onSseStreamOpened());
    };

    final initial = widget.initialChatId;
    if (initial != null && initial.isNotEmpty) {
      widget.listController?.setActiveChatId(initial);
      unawaited(_loadSessionForChatId(initial));
    } else {
      setState(() {
        _sessionError =
            'Abra uma conversa pela lista. O atendimento inicia no app do carteiro.';
        _sessionLoading = false;
      });
    }
  }

  void _onSseChatUpdateChained(RealtimeChatUpdate u) {
    _chainedOnChatUpdate?.call(u);
    _maybeMergeThreadOnChatUpdate(u);
  }

  void _onIncomingLineChained(ChatMessage m) {
    _chainedIncomingLine?.call(m);
    _handleIncomingLineForThread(m);
  }

  void _handleIncomingLineForThread(ChatMessage m) {
    if (!mounted) return;
    final cid = _chatId?.trim();
    if (cid == null || m.chatId != cid) return;
    setState(() => _messages = [..._messages, m]);
    _maybeSendVisualizadaForIncoming(
      msgId: m.msgId,
      chatId: m.chatId,
      sender: m.sender,
      visualizada: m.visualizada,
    );
    _scrollToBottom();
  }

  void _maybeMergeThreadOnChatUpdate(RealtimeChatUpdate u) {
    final eventChatId = u.chatId.trim();
    final openId = _chatId?.trim() ?? '';
    if (eventChatId.isEmpty || openId.isEmpty || eventChatId != openId) {
      return;
    }
    unawaited(_mergeIncrementalThread());
  }

  void _onUnhandledSocketMessage(String msg) {
    if (!mounted) return;
    try {
      final data = jsonDecode(msg);
      if (data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final type = map['type']?.toString().trim().toLowerCase();
      if (type == 'pong') return;
      if (type == 'messagestatus') return;

      var chatId = map['chatId']?.toString();
      if (chatId == null && _chatId != null) {
        chatId = _chatId;
      }
      if (chatId != null &&
          _chatId != null &&
          chatId.isNotEmpty &&
          chatId != _chatId) {
        return;
      }

      final sender = map['sender']?.toString();
      if (sender == null) return;

      final ts = _timestampFromMap(map);
      final content = map['content']?.toString() ?? '';
      final mid =
          MessageMergeService.stringId(map['msgId']) ??
              MessageMergeService.stringId(map['id']) ??
              'raw-$ts';

      setState(() {
        _messages.add(
          ChatMessage(
            msgId: mid,
            serverId: MessageMergeService.stringId(map['id']),
            chatId: chatId ?? _chatId ?? '',
            sender: sender,
            content: content,
            timestampMillis: ts,
            recebida: map['recebida'] == true,
            visualizada: map['visualizada'] == true,
          ),
        );
      });
      _maybeSendVisualizadaForIncoming(
        msgId: mid,
        chatId: chatId ?? _chatId,
        sender: sender,
        visualizada: map['visualizada'] == true,
      );
      _scrollToBottom();
    } catch (e, st) {
      debugPrint('Realtime fallback parse: $e\n$st');
    }
  }

  int _timestampFromMap(Map<String, dynamic> map) {
    final ts = map['timestampMillis'];
    if (ts is num) return ts.toInt();
    final ts2 = map['timestamp'];
    if (ts2 is num) return ts2.toInt();
    return DateTime.now().millisecondsSinceEpoch;
  }

  void _applyStatusUpdate(RealtimeMessageStatus s) {
    if (!mounted) return;
    final chatId = s.chatId;
    final msgId = s.msgId;
    if (chatId == null || msgId == null) return;

    final ds = s.deliveryStatus.trim().toUpperCase();
    final flagR = s.recebida;
    final flagV = s.visualizada;
    if (ds.isEmpty && !flagR && !flagV) return;

    setState(() {
      for (var i = 0; i < _messages.length; i++) {
        final m = _messages[i];
        final mid = MessageMergeService.stringId(m.msgId);
        final midAlt = MessageMergeService.stringId(m.serverId);
        if (msgId != mid && msgId != midAlt) continue;

        final rowChat = m.chatId;
        final inThisChat = rowChat.isNotEmpty
            ? rowChat == chatId
            : (_chatId?.trim() == chatId);
        if (!inThisChat) continue;

        var nextR = m.recebida;
        var nextV = m.visualizada;
        if (ds == 'RECEBIDA') nextR = true;
        if (ds == 'VISUALIZADA') {
          nextR = true;
          nextV = true;
        }
        if (flagR) nextR = true;
        if (flagV) {
          nextV = true;
          nextR = true;
        }
        _messages[i] = m.copyWith(recebida: nextR, visualizada: nextV);
        break;
      }
    });
  }

  void _maybeSendVisualizadaForIncoming({
    required String msgId,
    required String? chatId,
    required String sender,
    required bool visualizada,
  }) {
    if (sender.isEmpty || sender == widget.userId) return;
    if (visualizada) return;
    final cid = chatId?.trim();
    if (cid == null || cid.isEmpty) return;
    if (!_visualizadaEnviada.add(msgId)) return;
    unawaited(
      widget.repository.postDeliveryStatus(
        chatId: cid,
        msgId: msgId,
        deliveryStatus: 'VISUALIZADA',
        targetUserId: sender,
      ),
    );
  }

  Future<void> _onSseStreamOpened() async {
    if (!mounted) return;
    await _performCatchUp();
    await _drainPendingOutbound();
  }

  Future<void> _performCatchUp() async {
    try {
      await widget.listController?.load(showSpinner: false);
    } catch (e, st) {
      debugPrint('catch-up lista: $e\n$st');
    }
    if (!mounted) return;
    await _mergeIncrementalThread();
  }

  Future<void> _mergeIncrementalThread() async {
    if (!mounted) return;
    final cid = _chatId;
    if (cid == null) return;
    final since = MessageMergeService.maxTimestampMillis(_messages);
    try {
      late final List<ChatMessage> raw;
      if (since != null) {
        raw = await widget.repository.fetchMessages(cid, since: since, size: 200);
      } else if (_messages.isEmpty) {
        raw = await widget.repository.fetchMessages(cid, size: 200);
      } else {
        return;
      }
      if (!mounted || raw.isEmpty) return;
      final merged = MessageMergeService.mergeCatchUp(_messages, raw);
      setState(() => _messages = merged);
    } catch (e, st) {
      debugPrint('merge incremental: $e\n$st');
    }
  }

  Future<void> _drainPendingOutbound() async {
    final batch = ChatSseOutboundQueue.drain();
    var failedFrom = -1;
    for (var i = 0; i < batch.length; i++) {
      final p = batch[i];
      final ok = await widget.repository.postChatMessage(
        chatId: p.chatId,
        msgId: p.msgId,
        sender: p.sender,
        receiver: p.receiver,
        content: p.content,
        timestampMillis: p.timestampMillis,
      );
      if (!ok) {
        failedFrom = i;
        break;
      }
    }
    if (failedFrom >= 0) {
      for (var j = failedFrom; j < batch.length; j++) {
        ChatSseOutboundQueue.enqueue(batch[j]);
      }
    }
  }

  Future<void> _markAllReadFireAndForget() async {
    final id = _chatId;
    if (id == null) return;
    try {
      await widget.repository.markAllRead(chatId: id, userId: widget.userId);
    } catch (e, st) {
      debugPrint('markAllRead: $e\n$st');
    }
  }

  Future<void> _loadSessionForChatId(String chatId) async {
    setState(() {
      _sessionLoading = true;
      _sessionError = null;
    });
    try {
      final cacheKey = ChatSessionCache.key(
        idCorreios: widget.userId,
        codigosObjeto: widget.codigosObjeto,
        carteiroId: widget.receiverId,
      );
      ChatSessionCache.rememberChatId(cacheKey, chatId);
      if (!mounted) return;
      setState(() => _chatId = chatId);
      widget.listController?.setActiveChatId(chatId);
      final loaded = await widget.repository.fetchMessages(chatId);
      if (!mounted) return;
      setState(() => _messages = loaded);
      for (final row in loaded) {
        _maybeSendVisualizadaForIncoming(
          msgId: row.msgId,
          chatId: row.chatId,
          sender: row.sender,
          visualizada: row.visualizada,
        );
      }
      _scrollToBottom();
      await _markAllReadFireAndForget();
    } catch (e, st) {
      debugPrint('load chat $chatId: $e\n$st');
      if (mounted) setState(() => _sessionError = e.toString());
    } finally {
      if (mounted) setState(() => _sessionLoading = false);
    }
  }

  Future<void> _send() async {
    if (_input.text.trim().isEmpty) return;
    final chatId = _chatId;
    if (chatId == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(_sessionError ?? 'Aguarde a sessão.')),
      );
      return;
    }

    final msgId = _uuid.v4();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final text = _input.text;

    final message = ChatMessage(
      msgId: msgId,
      chatId: chatId,
      sender: widget.userId,
      content: text,
      timestampMillis: ts,
    );

    _input.clear();
    _scrollToBottom();
    setState(() => _messages = [..._messages, message]);

    final ok = await widget.repository.postChatMessage(
      chatId: chatId,
      msgId: msgId,
      sender: widget.userId,
      receiver: widget.receiverId,
      content: text,
      timestampMillis: ts,
    );
    if (!ok && mounted) {
      ChatSseOutboundQueue.enqueue(
        PendingChatTextMessage(
          chatId: chatId,
          msgId: msgId,
          sender: widget.userId,
          receiver: widget.receiverId,
          content: text,
          timestampMillis: ts,
        ),
      );
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Falha ao enviar — mensagem na fila.'),
        ),
      );
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Widget _deliveryTicks(ChatMessage msg, bool isMine) {
    if (!isMine) return const SizedBox.shrink();
    final v = msg.visualizada;
    final r = msg.recebida;
    final color = v
        ? Colors.blue.shade900
        : (r ? Colors.white.withValues(alpha: 0.85) : Colors.white54);
    return Padding(
      padding: const EdgeInsets.only(top: 2, left: 4),
      child: Icon(
        v || r ? Icons.done_all : Icons.check,
        size: 15,
        color: color,
      ),
    );
  }

  @override
  void dispose() {
    widget.listController?.setActiveChatId(null);
    if (widget.sharedSocket != null) {
      _socket.onChatUpdate = _chainedOnChatUpdate;
      _socket.onIncomingChatLine = _chainedIncomingLine;
    } else {
      _socket.onChatUpdate = null;
      _socket.onIncomingChatLine = null;
    }
    _socket.onUnhandledMessage = null;
    _socket.onMessageStatus = null;
    _socket.onStreamOpen = null;
    if (widget.sharedSocket == null) {
      _socket.dispose();
    } else {
      widget.reattachListSseHandler?.call();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _sessionLoading
        ? 'Abrindo sessão...'
        : (_chatId != null
            ? 'chatId: $_chatId'
            : (_sessionError ?? widget.receiverId));
    return SafeArea(
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          leading: Navigator.canPop(context)
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.of(context).maybePop(),
                )
              : null,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Chat'),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(12),
                itemCount: _messages.length,
                itemBuilder: (_, i) {
                  final msg = _messages[i];
                  final isMine = msg.sender == widget.userId;
                  return Align(
                    alignment:
                        isMine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: isMine ? Colors.blue[300] : Colors.grey[300],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Flexible(
                            child: Text(
                              msg.content,
                              style: const TextStyle(color: Colors.black87),
                            ),
                          ),
                          _deliveryTicks(msg, isMine),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      decoration: InputDecoration(
                        hintText: 'Mensagem…',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onSubmitted: (_) => unawaited(_send()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.send, color: Colors.blue),
                    onPressed:
                        (_chatId != null && !_sessionLoading) ? () => unawaited(_send()) : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
