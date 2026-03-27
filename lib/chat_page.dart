import 'dart:async';
import 'dart:convert';

import 'package:chat_minimo_flutter/chat_history_api.dart';
import 'package:chat_minimo_flutter/chat_list_notifier.dart';
import 'package:chat_minimo_flutter/chat_realtime_service.dart';
import 'package:chat_minimo_flutter/chat_session_cache.dart';
import 'package:chat_minimo_flutter/chat_sse_outbound_queue.dart';
import 'package:chat_minimo_flutter/sse_service.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

class ChatPage extends StatefulWidget {
  final String userId;
  final String receiverId;

  final String? apiBaseUrl;

  final List<String> codigosObjeto;

  /// Quando vindo da lista: mesmo socket global; não dar [dispose] nele.
  final ChatRealtimeService? sharedSocket;

  /// Lista por trás da rota — zera unread local enquanto esta conversa está em foco.
  final ChatListNotifier? listNotifier;

  /// Obrigatório no fluxo **cidadão**: o cliente não cria sessão; só entra em chat já existente (carteiro inicia).
  final String? initialChatId;

  /// Com [sharedSocket] + SSE: chamado no [dispose] para voltar a registrar `onStreamOpen` da lista (ex.: `POST /chat/historico`).
  final VoidCallback? reattachListSseHandler;

  const ChatPage({
    super.key,
    required this.userId,
    required this.receiverId,
    this.apiBaseUrl,
    this.codigosObjeto = const [],
    this.sharedSocket,
    this.listNotifier,
    this.initialChatId,
    this.reattachListSseHandler,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  static const _uuid = Uuid();

  late ChatRealtimeService socket;
  /// Com [sharedSocket]: handler da lista ([ChatListNotifier.applyChatUpdate]) antes de empilhar o merge da thread.
  void Function(Map<String, dynamic>)? _chainedOnChatUpdate;

  List<Map<String, dynamic>> messages = [];
  final TextEditingController input = TextEditingController();
  final ScrollController scroll = ScrollController();
  String? _chatId;
  bool _sessionLoading = false;
  String? _sessionError;
  final Set<String> _visualizadaEnviada = {};

  @override
  void initState() {
    super.initState();

    if (widget.sharedSocket != null) {
      socket = widget.sharedSocket!;
      _chainedOnChatUpdate = socket.onChatUpdate;
      socket.onChatUpdate = _onSseChatUpdateChained;
    } else {
      final api = widget.apiBaseUrl;
      socket = SseService(
        widget.userId,
        baseUrl: api ?? 'http://127.0.0.1:9091',
      );
      socket.onChatUpdate = _onSseChatUpdateChained;
      socket.connect();
    }

    socket.onMessage = _onSocketMessage;
    socket.onStreamOpen = () {
      unawaited(_onSseStreamOpened());
    };

    final initial = widget.initialChatId;
    if (initial != null && initial.isNotEmpty) {
      widget.listNotifier?.setActiveChatId(initial);
      _loadSessionForChatId(initial);
    } else {
      setState(() {
        _sessionError =
            'No fluxo de produção o cidadão não inicia o chat. Abra uma conversa pela lista — o atendimento começa no app do carteiro (LOEC → objeto → idCorreios → primeira mensagem).';
        _sessionLoading = false;
      });
    }
  }

  /// API envia novas mensagens no SSE como `chatUpdate` (metadados); a thread precisa de GET incremental (`since`).
  void _onSseChatUpdateChained(Map<String, dynamic> map) {
    _chainedOnChatUpdate?.call(map);
    _maybeMergeThreadOnChatUpdate(map);
  }

  void _maybeMergeThreadOnChatUpdate(Map<String, dynamic> map) {
    final eventChatId = map['chatId']?.toString().trim() ?? '';
    final openId = _chatId?.trim() ?? '';
    if (eventChatId.isEmpty || openId.isEmpty || eventChatId != openId) {
      return;
    }
    unawaited(_mergeIncrementalThread());
  }

  void _onSocketMessage(String msg) {
    if (!mounted) return;
    try {
      final data = jsonDecode(msg);
      if (data is! Map) return;
      final map = Map<String, dynamic>.from(data);

      final type = map['type']?.toString().trim().toLowerCase();
      if (type == 'pong') return;

      if (type == 'messagestatus') {
        _applyStatusUpdate(map);
        return;
      }

      if (map['chatId'] == null && _chatId != null) {
        map['chatId'] = _chatId;
      }
      if (map['msgId'] == null && map['id'] != null) {
        map['msgId'] = map['id'].toString();
      }

      final incomingChatId = map['chatId']?.toString();
      if (incomingChatId != null &&
          incomingChatId.isNotEmpty &&
          _chatId != null &&
          incomingChatId != _chatId) {
        return;
      }

      if (!mounted) return;
      setState(() {
        messages.add(map);
      });

      _maybeSendVisualizadaForIncoming(map);

      _scrollToBottom();
    } catch (e, st) {
      debugPrint('Realtime JSON inválido ou erro ao tratar: $e\n$st');
    }
  }

  void _applyStatusUpdate(Map<String, dynamic> data) {
    if (!mounted) return;
    final chatId = ChatHistoryApi.stringId(data['chatId']);
    final msgId = ChatHistoryApi.stringId(data['msgId']);
    if (chatId == null || msgId == null) return;

    final ds = data['deliveryStatus']?.toString().trim().toUpperCase() ?? '';
    final flagR = _truthy(data['recebida']);
    final flagV = _truthy(data['visualizada']);
    if (ds.isEmpty && !flagR && !flagV) return;

    setState(() {
      for (var i = 0; i < messages.length; i++) {
        final m = messages[i];
        final mid = ChatHistoryApi.stringId(m['msgId']);
        final midAlt = ChatHistoryApi.stringId(m['id']);
        if (msgId != mid && msgId != midAlt) continue;

        final rowChat = ChatHistoryApi.stringId(m['chatId']);
        final inThisChat = (rowChat != null && rowChat.isNotEmpty)
            ? rowChat == chatId
            : (_chatId?.trim() == chatId);
        if (!inThisChat) continue;
        final next = Map<String, dynamic>.from(m);
        if (ds == 'RECEBIDA') {
          next['recebida'] = true;
        } else if (ds == 'VISUALIZADA') {
          next['recebida'] = true;
          next['visualizada'] = true;
        }
        if (flagR) next['recebida'] = true;
        if (flagV) {
          next['visualizada'] = true;
          next['recebida'] = true;
        }
        messages[i] = next;
        break;
      }
    });
  }

  static bool _truthy(dynamic v) {
    if (v == true) return true;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.trim().toLowerCase();
      return s == 'true' || s == '1';
    }
    return false;
  }

  void _maybeSendVisualizadaForIncoming(Map<String, dynamic> map) {
    final sender = map['sender']?.toString();
    if (sender == null ||
        sender.isEmpty ||
        sender == widget.userId) {
      return;
    }
    if (map['visualizada'] == true) return;
    final msgId =
        map['msgId']?.toString() ?? map['id']?.toString();
    final chatId = map['chatId']?.toString() ?? _chatId;
    if (msgId == null ||
        msgId.isEmpty ||
        chatId == null ||
        chatId.isEmpty) {
      debugPrint(
        'VISUALIZADA não enviada (falta msgId/chatId): msgId=$msgId chatId=$chatId',
      );
      return;
    }
    if (_visualizadaEnviada.contains(msgId)) return;
    _visualizadaEnviada.add(msgId);
    _sendVisualizada(msgId: msgId, chatId: chatId, targetUserId: sender);
  }

  void _sendVisualizada({
    required String msgId,
    required String chatId,
    required String targetUserId,
  }) {
    final base = widget.apiBaseUrl;
    if (base == null || base.isEmpty) return;
    unawaited(_postDeliveryStatusAsync(
      base: base,
      chatId: chatId,
      msgId: msgId,
      targetUserId: targetUserId,
    ));
  }

  Future<void> _postDeliveryStatusAsync({
    required String base,
    required String chatId,
    required String msgId,
    required String targetUserId,
  }) async {
    try {
      await ChatHistoryApi(apiBaseUrl: base).postDeliveryStatus(
        chatId: chatId,
        msgId: msgId,
        deliveryStatus: 'VISUALIZADA',
        targetUserId: targetUserId,
      );
    } catch (e, st) {
      debugPrint('postDeliveryStatus: $e\n$st');
    }
  }

  Future<void> _onSseStreamOpened() async {
    if (!mounted) return;
    await _performCatchUp();
    await _drainPendingOutbound();
  }

  Future<void> _performCatchUp() async {
    final base = widget.apiBaseUrl;
    if (base == null || base.isEmpty) return;
    try {
      await widget.listNotifier?.load(showSpinner: false);
    } catch (e, st) {
      debugPrint('catch-up lista: $e\n$st');
    }
    if (!mounted) return;
    await _mergeIncrementalThread();
  }

  Future<void> _mergeIncrementalThread() async {
    final base = widget.apiBaseUrl;
    if (base == null || base.isEmpty || !mounted) return;
    final cid = _chatId;
    if (cid == null) return;
    final since = ChatHistoryApi.maxTimestampMillis(messages);
    final api = ChatHistoryApi(apiBaseUrl: base);
    late final List<Map<String, dynamic>> raw;
    try {
      if (since != null) {
        raw = await api.fetchMensagens(cid, since: since, size: 200);
      } else if (messages.isEmpty) {
        raw = await api.fetchMensagens(cid, size: 200);
      } else {
        return;
      }
      if (!mounted) return;
      final normalized = raw
          .map((m) => ChatHistoryApi.normalizeMessageRow(
                Map<String, dynamic>.from(m),
              ))
          .toList();
      if (normalized.isEmpty) return;
      final merged = ChatHistoryApi.mergeCatchUp(messages, normalized);
      setState(() {
        messages = merged;
      });
    } catch (e, st) {
      debugPrint('merge incremental mensagens: $e\n$st');
    }
  }

  Future<void> _drainPendingOutbound() async {
    final base = widget.apiBaseUrl;
    if (base == null || base.isEmpty) return;
    final api = ChatHistoryApi(apiBaseUrl: base);
    final batch = ChatSseOutboundQueue.drain();
    var failedFrom = -1;
    for (var i = 0; i < batch.length; i++) {
      final p = batch[i];
      final ok = await api.postChatMessage(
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
    final base = widget.apiBaseUrl;
    if (id == null || base == null || base.isEmpty) return;
    try {
      await ChatHistoryApi(apiBaseUrl: base).markAllRead(
        chatId: id,
        userId: widget.userId,
      );
    } catch (e, st) {
      debugPrint('markAllRead: $e\n$st');
    }
  }

  Future<void> _loadSessionForChatId(String chatId) async {
    final base = widget.apiBaseUrl;
    if (base == null || base.isEmpty) {
      setState(() {
        _sessionError =
            'Defina apiBaseUrl para carregar o histórico deste chat.';
      });
      return;
    }
    setState(() {
      _sessionLoading = true;
      _sessionError = null;
    });
    try {
      final api = ChatHistoryApi(apiBaseUrl: base);
      final cacheKey = ChatSessionCache.key(
        idCorreios: widget.userId,
        codigosObjeto: widget.codigosObjeto,
        carteiroId: widget.receiverId,
      );
      ChatSessionCache.rememberChatId(cacheKey, chatId);
      if (!mounted) return;
      setState(() => _chatId = chatId);
      widget.listNotifier?.setActiveChatId(chatId);
      final msgs = await api.fetchMensagens(chatId);
      if (!mounted) return;
      if (!mounted) return;
      final loaded = msgs
          .map((m) => ChatHistoryApi.normalizeMessageRow(
                Map<String, dynamic>.from(m),
              ))
          .toList();
      setState(() {
        messages = loaded;
      });
      for (final row in loaded) {
        _maybeSendVisualizadaForIncoming(row);
      }
      _scrollToBottom();
      await _markAllReadFireAndForget();
    } catch (e, st) {
      debugPrint('Falha ao carregar chat $chatId: $e\n$st');
      if (mounted) {
        setState(() => _sessionError = e.toString());
      }
    } finally {
      if (mounted) setState(() => _sessionLoading = false);
    }
  }

  Future<void> send() async {
    if (input.text.trim().isEmpty) return;

    final chatId = _chatId;
    if (chatId == null) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            _sessionError ??
                'Aguarde a sessão de chat (ou corrija apiBaseUrl/codigosObjeto).',
          ),
        ),
      );
      return;
    }

    final msgId = _uuid.v4();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final text = input.text;
    final message = {
      'msgId': msgId,
      'chatId': chatId,
      'sender': widget.userId,
      'receiver': widget.receiverId,
      'content': text,
      'timestamp': ts,
      'timestampMillis': ts,
      'recebida': false,
      'visualizada': false,
    };

    input.clear();
    _scrollToBottom();

    final base = widget.apiBaseUrl;
    if (base == null || base.isEmpty) return;
    setState(() {
      messages.add(message);
    });
    final ok = await ChatHistoryApi(apiBaseUrl: base).postChatMessage(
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
          content: Text('Falha ao enviar — mensagem na fila (reenvio ao reconectar SSE).'),
        ),
      );
    }
  }

  void _scrollToBottom() {
    Future.delayed(Duration(milliseconds: 100), () {
      if (scroll.hasClients) {
        scroll.animateTo(
          scroll.position.maxScrollExtent,
          duration: Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Widget _deliveryTicks(Map<String, dynamic> msg, bool isMine) {
    if (!isMine) return SizedBox.shrink();
    final v = ChatHistoryApi.deliveryTruthy(msg['visualizada']);
    final r = ChatHistoryApi.deliveryTruthy(msg['recebida']);
    final color = v
        ? Colors.blue.shade900
        : (r ? Colors.white.withValues(alpha: 0.85) : Colors.white54);
    return Padding(
      padding: EdgeInsets.only(top: 2, left: 4),
      child: Icon(
        v || r ? Icons.done_all : Icons.check,
        size: 15,
        color: color,
      ),
    );
  }

  @override
  void dispose() {
    widget.listNotifier?.setActiveChatId(null);
    if (widget.sharedSocket != null) {
      socket.onChatUpdate = _chainedOnChatUpdate;
    } else {
      socket.onChatUpdate = null;
    }
    socket.onMessage = null;
    socket.onStreamOpen = null;
    if (widget.sharedSocket == null) {
      socket.dispose();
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
              Text('Chat'),
              Text(subtitle, style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal)),
            ],
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: scroll,
                padding: EdgeInsets.all(12),
                itemCount: messages.length,
                itemBuilder: (_, i) {
                  final msg = messages[i];
                  final isMine = msg['sender'] == widget.userId;

                  return Align(
                    alignment:
                        isMine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      padding: EdgeInsets.all(12),
                      margin: EdgeInsets.symmetric(vertical: 4),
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
                              '${msg['content'] ?? ""}',
                              style: TextStyle(
                                color: isMine ? Colors.black87 : Colors.black87,
                              ),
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
              padding: EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      decoration: InputDecoration(
                        hintText: "Digite a mensagem...",
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onSubmitted: (_) => send(),
                    ),
                  ),
                  SizedBox(width: 8),
                  IconButton(
                    icon: Icon(Icons.send, color: Colors.blue),
                    onPressed:
                        (_chatId != null && !_sessionLoading) ? send : null,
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
