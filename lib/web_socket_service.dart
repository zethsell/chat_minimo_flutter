import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

class WebSocketService {
  final String userId;
  final String baseUrl;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;

  /// Incrementado a cada `connect()` para ignorar `onDone`/`onError` de conexões substituídas.
  int _connectGeneration = 0;

  bool connected = false;
  final _pending = <String>[];

  void Function(String message)? onMessage;

  void Function(Map<String, dynamic> event)? onChatUpdate;

  void Function(Map<String, dynamic> event)? onChatStatusChanged;

  /// Linha de conversa crua (`sender`+`chatId`+`content`…), independente de [onMessage].
  /// Mantém a lista atualizada quando [ChatPage] assume [onMessage] ou após `onMessage = null`.
  void Function(Map<String, dynamic> payload)? onIncomingChatMap;

  final Map<String, int> _dedupeChatUpdateMillis = {};

  WebSocketService(this.userId, {this.baseUrl = "ws://127.0.0.1:9091"});

  void _dispatchIncoming(String text) {
    try {
      final data = jsonDecode(text);
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        final t = map['type']?.toString();
        if (t == 'PONG') {
          return;
        }
        if (t == 'chatUpdate') {
          final canonical = map['canonical'] == true;
          final chatId = map['chatId']?.toString() ?? '';
          final lm = (map['lastMessageMillis'] is num)
              ? (map['lastMessageMillis'] as num).toInt()
              : 0;
          if (!canonical && chatId.isNotEmpty) {
            final last = _dedupeChatUpdateMillis[chatId] ?? 0;
            if (lm <= last + 5000) {
              return;
            }
          }
          if (chatId.isNotEmpty) {
            _dedupeChatUpdateMillis[chatId] = lm;
          }
          onChatUpdate?.call(map);
          return;
        }
        if (t == 'chatStatusChanged') {
          onChatStatusChanged?.call(map);
          return;
        }
        if (t == 'messageStatus') {
          onMessage?.call(text);
          return;
        }
        if (_looksLikeUserChatLine(map)) {
          onIncomingChatMap?.call(map);
        }
      }
    } catch (_) {
      /* cai para onMessage */
    }
    onMessage?.call(text);
  }

  static bool _looksLikeUserChatLine(Map<String, dynamic> map) {
    final t = map['type']?.toString().trim().toUpperCase();
    if (t != null && t.isNotEmpty) {
      if (t == 'PONG' ||
          t == 'CHATUPDATE' ||
          t == 'CHATSTATUSCHANGED' ||
          t == 'MESSAGESTATUS') {
        return false;
      }
    }
    final chatId = map['chatId']?.toString();
    if (chatId == null || chatId.isEmpty) return false;
    return map['sender'] != null;
  }

  void connect() {
    final int epoch = ++_connectGeneration;

    _subscription?.cancel();
    _subscription = null;

    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    connected = false;

    final url = "$baseUrl/ws?userId=$userId";
    print("🔌 Conectando WebSocket: $url");

    try {
      _channel = WebSocketChannel.connect(Uri.parse(url));

      _subscription = _channel!.stream.listen(
        (event) {
          if (epoch != _connectGeneration) return;

          final String text;
          if (event is String) {
            text = event;
          } else if (event is List<int>) {
            text = utf8.decode(event);
          } else {
            text = event.toString();
          }

          print("📥 Mensagem recebida → $text");
          _dispatchIncoming(text);
        },
        onDone: () {
          if (epoch != _connectGeneration) return;
          print("⚠️ Conexão fechada");
          connected = false;
          _scheduleRetry();
        },
        onError: (Object err, StackTrace st) {
          if (epoch != _connectGeneration) return;
          print("❌ Erro websocket: $err");
          connected = false;
          _scheduleRetry();
        },
      );

      connected = true;
      _flushPending();
    } catch (e) {
      if (epoch != _connectGeneration) return;
      print("❌ Falha ao conectar: $e");
      connected = false;
      _scheduleRetry();
    }
  }

  void sendMessage(Map msg) {
    final payload = jsonEncode(msg);

    if (!connected || _channel == null) {
      print("📥 offline → guardando msg: $payload");
      _pending.add(payload);
      return;
    }

    print("➡️ Enviando: $payload");
    try {
      _channel!.sink.add(payload);
    } catch (e) {
      print("❌ Falha ao enviar: $e");
      _pending.add(payload);
      connected = false;
      _scheduleRetry();
    }
  }

  void _flushPending() {
    if (!connected || _channel == null) return;

    while (_pending.isNotEmpty) {
      final msg = _pending.removeAt(0);
      print("📤 Enviando pendente: $msg");
      try {
        _channel!.sink.add(msg);
      } catch (e) {
        print("❌ Pendente falhou: $e");
        _pending.insert(0, msg);
        break;
      }
    }
  }

  void _scheduleRetry() {
    Future.delayed(const Duration(seconds: 2), () {
      print("♻️ Tentando reconectar...");
      connect();
    });
  }

  void dispose() {
    _connectGeneration++;
    _subscription?.cancel();
    _subscription = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    connected = false;
  }
}
