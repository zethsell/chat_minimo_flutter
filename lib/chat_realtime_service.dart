/// Transporte de eventos em tempo real (WebSocket legado ou SSE v3).
abstract class ChatRealtimeService {
  void Function(String message)? onMessage;

  void Function(Map<String, dynamic> event)? onChatUpdate;

  void Function(Map<String, dynamic> event)? onChatStatusChanged;

  void Function(Map<String, dynamic> payload)? onIncomingChatMap;

  /// Chamado após HTTP 2xx no SSE, antes de ler o stream (catch-up / fila).
  void Function()? onStreamOpen;

  bool connected = false;

  void connect();

  /// No modo WS envia JSON; no SSE normalmente não usado (REST separado).
  void sendMessage(Map<dynamic, dynamic> msg);

  void dispose();
}
