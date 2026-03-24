import 'dart:convert';

import 'package:chat_minimo_flutter/chat_history_api.dart';
import 'package:chat_minimo_flutter/web_socket_service.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

class ChatPage extends StatefulWidget {
  final String userId;
  final String receiverId;

  final String? apiBaseUrl;

  /// Se null, usa `ws://127.0.0.1:9090` (no Android use `adb reverse` ou passe URL explícita).
  final String? webSocketBaseUrl;

  final List<String> codigosObjeto;

  ChatPage({
    required this.userId,
    required this.receiverId,
    this.apiBaseUrl,
    this.webSocketBaseUrl,
    this.codigosObjeto = const [],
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

    socket = WebSocketService(
      widget.userId,
      baseUrl: widget.webSocketBaseUrl ?? 'ws://127.0.0.1:9090',
    );

    socket.onMessage = _onSocketMessage;

    socket.connect();
    _bootstrapSession();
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

      if (!mounted) return;
      setState(() {
        messages.add(map);
      });

      final sender = map['sender']?.toString();
      final msgId = map['msgId']?.toString();
      final chatId = map['chatId']?.toString();
      if (sender != null &&
          sender != widget.userId &&
          msgId != null &&
          chatId != null &&
          !_visualizadaEnviada.contains(msgId)) {
        _visualizadaEnviada.add(msgId);
        _sendVisualizada(msgId: msgId, chatId: chatId, targetUserId: sender);
      }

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

    final ds = data['deliveryStatus']?.toString().toUpperCase();
    final flagR = data['recebida'] == true;
    final flagV = data['visualizada'] == true;
    if ((ds == null || ds.isEmpty) && !flagR && !flagV) return;

    setState(() {
      for (var i = 0; i < messages.length; i++) {
        final m = messages[i];
        if (m['msgId']?.toString() != msgId ||
            m['chatId']?.toString() != chatId) {
          continue;
        }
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

  void _sendVisualizada({
    required String msgId,
    required String chatId,
    required String targetUserId,
  }) {
    socket.sendMessage({
      'type': 'messageStatus',
      'chatId': chatId,
      'msgId': msgId,
      'deliveryStatus': 'VISUALIZADA',
      'targetUserId': targetUserId,
      'receiver': targetUserId,
      'recebida': true,
      'visualizada': true,
    });
  }

  Future<void> _bootstrapSession() async {
    final base = widget.apiBaseUrl;
    if (base == null || base.isEmpty || widget.codigosObjeto.isEmpty) {
      setState(() {
        _sessionError =
            'Defina apiBaseUrl e codigosObjeto para criar/resolver a sessão antes de enviar.';
      });
      return;
    }
    setState(() {
      _sessionLoading = true;
      _sessionError = null;
    });
    try {
      final api = ChatHistoryApi(apiBaseUrl: base);
      final id = await api.ensureOpenChatId(
        idCorreios: widget.userId,
        codigosObjeto: widget.codigosObjeto,
        carteiroId: widget.receiverId,
      );
      if (!mounted) return;
      setState(() => _chatId = id);
      final msgs = await api.fetchMensagens(id);
      if (!mounted) return;
      setState(() {
        messages = msgs.map((m) {
          final row = Map<String, dynamic>.from(m);
          row['recebida'] = row['recebida'] == true;
          row['visualizada'] = row['visualizada'] == true;
          if (row['msgId'] == null && row['id'] != null) {
            row['msgId'] = row['id'].toString();
          }
          return row;
        }).toList();
      });
      _scrollToBottom();
    } catch (e, st) {
      debugPrint('Falha ao abrir sessão / histórico: $e\n$st');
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
    socket.dispose();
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
