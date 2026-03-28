import 'package:chat_minimo_flutter/data/datasources/chat_remote_data_source.dart';
import 'package:chat_minimo_flutter/data/mappers/historico_chat_mapper.dart';
import 'package:chat_minimo_flutter/data/mappers/message_row_mapper.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_summary.dart';
import 'package:chat_minimo_flutter/domain/repositories/chat_repository.dart';

/// Implementação de [ChatRepository] sobre [ChatRemoteDataSource] e mappers.
class ChatRepositoryImpl implements ChatRepository {
  ChatRepositoryImpl(this._remote);

  final ChatRemoteDataSource _remote;

  @override
  Future<List<ChatSummary>> fetchHistoricoChats({
    required String idCorreios,
    required List<String> codigosObjeto,
  }) async {
    final rows = await _remote.fetchHistoricoChats(
      idCorreios: idCorreios,
      codigosObjeto: codigosObjeto,
    );
    return rows.map((r) => HistoricoChatMapper.toSummary(r, idCorreios)).toList();
  }

  @override
  Future<void> markAllRead({
    required String chatId,
    required String userId,
  }) {
    return _remote.markAllRead(chatId: chatId, userId: userId);
  }

  @override
  Future<List<ChatMessage>> fetchMessages(
    String chatId, {
    int? since,
    int? size,
  }) async {
    final rows = await _remote.fetchMessages(chatId, since: since, size: size);
    return rows.map(MessageRowMapper.toEntity).toList();
  }

  @override
  Future<bool> postChatMessage({
    required String chatId,
    required String msgId,
    required String sender,
    required String receiver,
    required String content,
    required int timestampMillis,
  }) {
    return _remote.postChatMessage(
      chatId: chatId,
      msgId: msgId,
      sender: sender,
      receiver: receiver,
      content: content,
      timestampMillis: timestampMillis,
    );
  }

  @override
  Future<void> postDeliveryStatus({
    required String chatId,
    required String msgId,
    required String deliveryStatus,
    required String targetUserId,
  }) {
    return _remote.postDeliveryStatus(
      chatId: chatId,
      msgId: msgId,
      deliveryStatus: deliveryStatus,
      targetUserId: targetUserId,
    );
  }
}
