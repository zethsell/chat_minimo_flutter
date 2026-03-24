import 'dart:convert';

import 'package:http/http.dart' as http;

class ChatHistoryApi {
  ChatHistoryApi({
    required this.apiBaseUrl,
    this.httpClient,
  });

  final String apiBaseUrl;
  final http.Client? httpClient;

  Uri _u(String path) {
    final base = apiBaseUrl.endsWith('/')
        ? apiBaseUrl.substring(0, apiBaseUrl.length - 1)
        : apiBaseUrl;
    return Uri.parse('$base$path');
  }

  Future<List<Map<String, dynamic>>> fetchHistoricoChats({
    required String idCorreios,
    required List<String> codigosObjeto,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      final res = await client.post(
        _u('/chats/historico'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'idCorreios': idCorreios,
          'codigosObjeto': codigosObjeto,
        }),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception(
            'historico HTTP ${res.statusCode}: ${res.body}');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! List) {
        return [];
      }
      return decoded.cast<Map<String, dynamic>>();
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  Future<List<Map<String, dynamic>>> fetchMensagens(String chatId) async {
    final client = httpClient ?? http.Client();
    try {
      final res = await client.get(_u('/chats/$chatId/messages'));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception(
            'messages HTTP ${res.statusCode}: ${res.body}');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! List) {
        return [];
      }
      return decoded.cast<Map<String, dynamic>>();
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  Future<String?> resolveChatId({
    required String idCorreios,
    required List<String> codigosObjeto,
  }) async {
    final chats = await fetchHistoricoChats(
      idCorreios: idCorreios,
      codigosObjeto: codigosObjeto,
    );
    if (chats.isEmpty) return null;
    final id = chats.first['id'];
    return id?.toString();
  }

  /// Cria sessão em `POST /chats` (message-server-api). Retorna o `id` do chat.
  Future<String> createChat({
    required String idCorreios,
    required List<String> codigosObjeto,
    String? carteiroId,
    String? numeroLoec,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      final body = <String, dynamic>{
        'idCorreios': idCorreios,
        'codigosObjeto': codigosObjeto,
      };
      if (carteiroId != null && carteiroId.isNotEmpty) {
        body['carteiroId'] = carteiroId;
      }
      if (numeroLoec != null && numeroLoec.isNotEmpty) {
        body['numeroLoec'] = numeroLoec;
      }
      final res = await client.post(
        _u('/chats'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('create chat HTTP ${res.statusCode}: ${res.body}');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! Map) {
        throw Exception('Resposta POST /chats inválida');
      }
      final id = decoded['id'];
      if (id == null) {
        throw Exception('POST /chats sem campo id');
      }
      return id.toString();
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  /// Histórico existente ou novo `POST /chats` se não houver sessão.
  Future<String> ensureOpenChatId({
    required String idCorreios,
    required List<String> codigosObjeto,
    String? carteiroId,
  }) async {
    final existing = await resolveChatId(
      idCorreios: idCorreios,
      codigosObjeto: codigosObjeto,
    );
    if (existing != null) return existing;
    return createChat(
      idCorreios: idCorreios,
      codigosObjeto: codigosObjeto,
      carteiroId: carteiroId,
    );
  }
}
