import 'package:chat_minimo_flutter/chat_page.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

/// Host da máquina onde rodam API (9641), proxy WS (9091) e message-server (9090).
/// Aparelho físico: `flutter run --dart-define=DEMO_HOST=192.168.x.x`
/// Ou `adb reverse` nas portas que usar.
const String _demoHostFromEnv = String.fromEnvironment('DEMO_HOST', defaultValue: '');

/// App **cidadão** (idCorreios) deve falar WebSocket com o **proxyapp** (porta local 9091).
/// App **carteiro** / demo Kotlin → message-server direto (9090).
/// Só message-server, sem proxy: `--dart-define=WS_PORT=9090`
const String _wsPort = String.fromEnvironment('WS_PORT', defaultValue: '9091');

void main() {
  final host = _demoHostFromEnv.isNotEmpty
      ? _demoHostFromEnv
      : (defaultTargetPlatform == TargetPlatform.android
          ? '10.0.2.2'
          : '127.0.0.1');

  runApp(MaterialApp(
    home: ChatPage(
      userId: "idCorreios_123",
      receiverId: "matricula_123",
      apiBaseUrl: "http://$host:9641",
      webSocketBaseUrl: "ws://$host:$_wsPort",
      codigosObjeto: const ["AN123456789BR"],
    ),
  ));
}
