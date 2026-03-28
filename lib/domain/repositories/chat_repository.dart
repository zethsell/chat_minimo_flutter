import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_summary.dart';

/// Contrato de acesso ao backend de chat (REST via proxyapp).
abstract class ChatRepository {
  /// Carrega a lista de conversas para [idCorreios] e [codigosObjeto].
  Future<List<ChatSummary>> fetchHistoricoChats({
    required String idCorreios,
    required List<String> codigosObjeto,
  });

  /// Marca todas as mensagens como lidas para [userId] na sessão [chatId].
  Future<void> markAllRead({
    required String chatId,
    required String userId,
  });

  /// Mensagens da sessão; [since] filtra incrementalmente.
  Future<List<ChatMessage>> fetchMessages(
    String chatId, {
    int? since,
    int? size,
  });

  /// Envia uma mensagem de texto; retorna `false` se o HTTP não for 2xx.
  Future<bool> postChatMessage({
    required String chatId,
    required String msgId,
    required String sender,
    required String receiver,
    required String content,
    required int timestampMillis,
  });

  /// Atualiza estado de entrega (ex.: VISUALIZADA).
  Future<void> postDeliveryStatus({
    required String chatId,
    required String msgId,
    required String deliveryStatus,
    required String targetUserId,
  });
}
