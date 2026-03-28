import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';
import 'package:chat_minimo_flutter/domain/events/realtime_events.dart';

/// Transporte de eventos em tempo real (SSE).
abstract class ChatRealtimeService {
  void Function(String rawJson)? onUnhandledMessage;

  void Function(RealtimeChatUpdate event)? onChatUpdate;

  void Function(RealtimeChatStatusChanged event)? onChatStatusChanged;

  void Function(RealtimeMessageStatus event)? onMessageStatus;

  void Function(ChatMessage line)? onIncomingChatLine;

  void Function()? onStreamOpen;

  bool connected = false;

  void connect();

  void dispose();
}
