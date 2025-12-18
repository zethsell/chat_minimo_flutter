import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as status;

class WebSocketService {
  final String userId;
  WebSocketChannel? _channel;

  bool connected = false;
  final _pending = <String>[];

  void Function(String message)? onMessage;

  WebSocketService(this.userId);

  void connect() {
    final url = "ws://127.0.0.1:9090/ws/chat?userId=$userId";
    print("🔌 Conectando ao BFF: $url");

    try {
      _channel = WebSocketChannel.connect(Uri.parse(url));

      connected = true;

      _channel!.stream.listen(
            (event) {
          print("📥 Mensagem recebida → $event");
          if (onMessage != null) {
            onMessage!(event);
          }
        },
        onDone: () {
          print("⚠️ Conexão fechada");
          connected = false;
          _retry();
        },
        onError: (err) {
          print("❌ Erro websocket: $err");
          connected = false;
          _retry();
        },
      );

      // envia mensagens pendentes
      _flushPending();

    } catch (e) {
      print("❌ Falha ao conectar: $e");
      _retry();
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
    _channel!.sink.add(payload);
  }

  void _flushPending() {
    if (!connected) return;

    while (_pending.isNotEmpty) {
      final msg = _pending.removeAt(0);
      print("📤 Enviando pendente: $msg");
      _channel!.sink.add(msg);
    }
  }

  void _retry() {
    Future.delayed(Duration(seconds: 2), () {
      print("♻️ Tentando reconectar...");
      connect();
    });
  }

  void dispose() {
    _channel?.sink.close();
  }
}