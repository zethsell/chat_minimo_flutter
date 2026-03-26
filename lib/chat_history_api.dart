import 'dart:convert';

import 'package:http/http.dart' as http;

/// Cliente HTTP do app **cidadão**: fala só com o **proxyapp** (`/chat/...` → message-server-api).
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

  /// Lista chats — corpo só **idCorreios** + **codigosObjeto** (paridade Kotlin/BFF/proxyapp).
  Future<List<Map<String, dynamic>>> fetchHistoricoChats({
    required String idCorreios,
    required List<String> codigosObjeto,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      final res = await client.post(
        _u('/chat/historico'),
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
      return _parseHistoricoResponse(res.body);
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  /// Resposta em lista JSON ou envelope `{ "content": [ ... ] }` (API paginada).
  List<Map<String, dynamic>> _parseHistoricoResponse(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (decoded is Map) {
      final m = Map<String, dynamic>.from(decoded);
      final content = m['content'];
      if (content is List) {
        return content
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }
    return [];
  }

  Future<void> markAllRead({
    required String chatId,
    required String userId,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      final res = await client.patch(
        _u('/chat/sessoes/$chatId'),
        headers: {'Content-Type': 'application/json'},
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

  Future<List<Map<String, dynamic>>> fetchMensagens(String chatId) async {
    final client = httpClient ?? http.Client();
    try {
      final res = await client.get(_u('/chat/sessoes/$chatId/messages'));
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

  /// Cria sessão em `POST /chat/sessoes` — uso típico **carteiro / backoffice** após LOEC e resolução de idCorreios por objeto.
  /// O app **cidadão** não deve chamar (não inicia o chat).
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
        _u('/chat/sessoes'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('create chat HTTP ${res.statusCode}: ${res.body}');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! Map) {
        throw Exception('Resposta POST /chat/sessoes inválida');
      }
      final id = decoded['id'];
      if (id == null) {
        throw Exception('POST /chat/sessoes sem campo id');
      }
      return id.toString();
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  /// Histórico existente ou criação — **não** usar no app cidadão; manter para testes integrados / app carteiro.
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
