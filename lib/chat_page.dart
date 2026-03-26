import 'dart:convert';

import 'package:chat_minimo_flutter/chat_history_api.dart';
import 'package:chat_minimo_flutter/chat_list_notifier.dart';
import 'package:chat_minimo_flutter/chat_session_cache.dart';
import 'package:chat_minimo_flutter/web_socket_service.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

class ChatPage extends StatefulWidget {
  final String userId;
  final String receiverId;

  final String? apiBaseUrl;

  /// Se null, usa `ws://127.0.0.1:9091` (proxyapp local; `adb reverse` se precisar).
  final String? webSocketBaseUrl;

  final List<String> codigosObjeto;

  /// Quando vindo da lista: mesmo socket global; não dar [dispose] nele.
  final WebSocketService? sharedSocket;

  /// Lista por trás da rota — zera unread local enquanto esta conversa está em foco.
  final ChatListNotifier? listNotifier;

  /// Obrigatório no fluxo **cidadão**: o cliente não cria sessão; só entra em chat já existente (carteiro inicia).
  final String? initialChatId;

  ChatPage({
    required this.userId,
    required this.receiverId,
    this.apiBaseUrl,
    this.webSocketBaseUrl,
    this.codigosObjeto = const [],
    this.sharedSocket,
    this.listNotifier,
    this.initialChatId,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  static const _uuid = Uuid();

  late WebSocketService socket;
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
    } else {
      socket = WebSocketService(
        widget.userId,
        baseUrl: widget.webSocketBaseUrl ?? 'ws://127.0.0.1:9091',
      );
      socket.connect();
    }

    socket.onMessage = _onSocketMessage;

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

  void _onSocketMessage(String msg) {
    if (!mounted) return;
    try {
      final data = jsonDecode(msg);
      if (data is! Map) return;
      final map = Map<String, dynamic>.from(data);

      final type = map['type']?.toString();
      if (type == 'PONG') return;

      if (type == 'messageStatus') {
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
      debugPrint('WS JSON inválido ou erro ao tratar: $e\n$st');
    }
  }

  void _applyStatusUpdate(Map<String, dynamic> data) {
    if (!mounted) return;
    final chatId = data['chatId']?.toString();
    final msgId = data['msgId']?.toString();
    if (chatId == null || msgId == null) return;

    final ds = data['deliveryStatus']?.toString().trim().toUpperCase() ?? '';
    final flagR = data['recebida'] == true;
    final flagV = data['visualizada'] == true;
    if (ds.isEmpty && !flagR && !flagV) return;

    setState(() {
      for (var i = 0; i < messages.length; i++) {
        final m = messages[i];
        final mid = m['msgId']?.toString();
        final midAlt = m['id']?.toString();
        if (mid != msgId && midAlt != msgId) continue;

        final rowChat = m['chatId']?.toString();
        final inThisChat = (rowChat != null && rowChat.isNotEmpty)
            ? rowChat == chatId
            : (_chatId == chatId);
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
    socket.sendMessage({
      'type': 'messageStatus',
      'chatId': chatId,
      'msgId': msgId,
      'sender': widget.userId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'deliveryStatus': 'VISUALIZADA',
      'targetUserId': targetUserId,
      'receiver': targetUserId,
      'recebida': true,
      'visualizada': true,
    });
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
      final loaded = msgs.map((m) {
        final row = Map<String, dynamic>.from(m);
        row['recebida'] = row['recebida'] == true;
        row['visualizada'] = row['visualizada'] == true;
        if (row['msgId'] == null && row['id'] != null) {
          row['msgId'] = row['id'].toString();
        }
        return row;
      }).toList();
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

  void send() {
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
    final message = {
      'msgId': msgId,
      'chatId': chatId,
      'sender': widget.userId,
      'receiver': widget.receiverId,
      'content': input.text,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'recebida': false,
      'visualizada': false,
    };

    socket.sendMessage(message);

    setState(() {
      messages.add(message);
    });

    input.clear();
    _scrollToBottom();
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
    final v = msg['visualizada'] == true;
    final r = msg['recebida'] == true;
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
    socket.onMessage = null;
    if (widget.sharedSocket == null) {
      socket.dispose();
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
