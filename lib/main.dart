import 'package:chat_minimo_flutter/chat_list_page.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

/// Host onde roda o **proxyapp** (HTTP + WS na mesma porta; local típico 9091).
/// Aparelho físico: `flutter run --dart-define=DEMO_HOST=192.168.x.x`
/// Ou `adb reverse tcp:9091 tcp:9091` (e equivalente se mudar a porta).
const String _demoHostFromEnv = String.fromEnvironment('DEMO_HOST', defaultValue: '');

/// Porta do proxyapp (`application-local`: 9091). Não use message-server-api (9641) no app cidadão.
const String _proxyPort = String.fromEnvironment('PROXY_PORT', defaultValue: '9091');

void main() {
  final host = _demoHostFromEnv.isNotEmpty
      ? _demoHostFromEnv
      : (defaultTargetPlatform == TargetPlatform.android
          ? '10.0.2.2'
          : '127.0.0.1');

  final base = 'http://$host:$_proxyPort';
  final wsBase = 'ws://$host:$_proxyPort';

  /// **Fluxo de teste (alvo produção):** carga LOEC → resolve **idCorreios pelo objeto** → **carteiro**
  /// cria a sessão e envia a **primeira mensagem** → **cidadão** só vê a lista e responde (nunca chama `POST /chat/sessoes`).
  ///
  /// Este app é **cidadão**: `userId` = idCorreios; `receiverId` = matrícula (peer ao responder).
  /// App **Kotlin** = carteiro: matrícula no WS + historico por `carteiroId` + idCorreios do cidadão na conversa.
  const idCorreiosDemo = 'idCorreios_123';
  const matriculaCarteiroDemo = 'matricula_123';

  runApp(MaterialApp(
    home: ChatListPage(
      userId: idCorreiosDemo,
      receiverId: matriculaCarteiroDemo,
      apiBaseUrl: base,
      webSocketBaseUrl: wsBase,
      codigosObjeto: const ["AN123456789BR"],
    ),
  ));
}
