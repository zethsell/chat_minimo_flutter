import 'dart:convert';

import 'package:chat_minimo_flutter/data/dto/historico_chat_row_dto.dart';
import 'package:chat_minimo_flutter/data/dto/json_read.dart';
import 'package:chat_minimo_flutter/data/dto/message_row_dto.dart';
import 'package:http/http.dart' as http;

/// Cliente HTTP bruto contra o proxyapp (`/chat/...`). Devolve apenas DTOs.
class ChatRemoteDataSource {
  ChatRemoteDataSource({
    required this.apiBaseUrl,
    this.httpClient,
  });

  final String apiBaseUrl;
  final http.Client? httpClient;

  Uri _uri(String path) {
    final base = apiBaseUrl.endsWith('/')
        ? apiBaseUrl.substring(0, apiBaseUrl.length - 1)
        : apiBaseUrl;
    return Uri.parse('$base$path');
  }

  /// `POST /chat/historico`
  Future<List<HistoricoChatRowDto>> fetchHistoricoChats({
    required String idCorreios,
    required List<String> codigosObjeto,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      final res = await client.post(
        _uri('/chat/historico'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'idCorreios': idCorreios,
          'codigosObjeto': codigosObjeto,
        }),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('historico HTTP ${res.statusCode}: ${res.body}');
      }
      final decoded = jsonDecode(res.body);
      return JsonRead.listFromRootOrContent(decoded)
          .map(HistoricoChatRowDto.decode)
          .toList();
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  /// `PATCH /chat/sessoes/:id` com `markAllRead`.
  Future<void> markAllRead({
    required String chatId,
    required String userId,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      final res = await client.patch(
        _uri('/chat/sessoes/$chatId'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'action': 'markAllRead',
          'userId': userId,
        }),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('markAllRead HTTP ${res.statusCode}: ${res.body}');
      }
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  /// `GET /chat/sessoes/:id/messages`
  Future<List<MessageRowDto>> fetchMessages(
    String chatId, {
    int? since,
    int? size,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      var uri = _uri('/chat/sessoes/$chatId/messages');
      final q = <String, String>{};
      if (since != null) q['since'] = '$since';
      if (size != null) q['size'] = '$size';
      if (q.isNotEmpty) {
        uri = uri.replace(queryParameters: {...uri.queryParameters, ...q});
      }
      final res = await client.get(
        uri,
        headers: {'Accept': 'application/json'},
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('messages HTTP ${res.statusCode}: ${res.body}');
      }
      final decoded = jsonDecode(res.body);
      return JsonRead.listFromRootOrContent(decoded)
          .map(MessageRowDto.decode)
          .toList();
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  /// `POST /chat/sessoes/:id/messages`
  Future<bool> postChatMessage({
    required String chatId,
    required String msgId,
    required String sender,
    required String receiver,
    required String content,
    required int timestampMillis,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      final res = await client.post(
        _uri('/chat/sessoes/$chatId/messages'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'msgId': msgId,
          'sender': sender,
          'receiver': receiver,
          'content': content,
          'timestampMillis': timestampMillis,
        }),
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  /// `POST /chat/sessoes/:id/delivery-status`
  Future<void> postDeliveryStatus({
    required String chatId,
    required String msgId,
    required String deliveryStatus,
    required String targetUserId,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      final res = await client.post(
        _uri('/chat/sessoes/$chatId/delivery-status'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'msgId': msgId,
          'deliveryStatus': deliveryStatus,
          'targetUserId': targetUserId,
        }),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception(
          'delivery-status HTTP ${res.statusCode}: ${res.body}',
        );
      }
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }
}
