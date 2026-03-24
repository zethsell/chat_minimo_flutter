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

  WebSocketService(this.userId, {this.baseUrl = "ws://127.0.0.1:9090"});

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
          onMessage?.call(text);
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
