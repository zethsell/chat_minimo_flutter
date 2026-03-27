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

  /// Raiz lista ou envelope `{ "content": [ ... ] }` (message-server-api / Flux).
  static List<Map<String, dynamic>> _parseMessagesBody(String body) {
    if (body.trim().isEmpty) return [];
    final decoded = jsonDecode(body);
    if (decoded is List) {
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (decoded is Map) {
      final m = Map<String, dynamic>.from(decoded);
      final c = m['content'];
      if (c is List) {
        return c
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

  static String? stringId(dynamic v) {
    if (v == null) return null;
    if (v is String) {
      final t = v.trim();
      return t.isEmpty ? null : t;
    }
    if (v is num) {
      final d = v.toDouble();
      if (d % 1 == 0) return d.toInt().toString();
      return v.toString().trim().isEmpty ? null : v.toString().trim();
    }
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static bool deliveryTruthy(dynamic v) {
    if (v == true) return true;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.trim().toLowerCase();
      return s == 'true' || s == '1';
    }
    return false;
  }

  static Map<String, dynamic> normalizeMessageRow(Map<String, dynamic> row) {
    final m = Map<String, dynamic>.from(row);
    m['recebida'] = deliveryTruthy(m['recebida']);
    m['visualizada'] = deliveryTruthy(m['visualizada']);
    final mid = stringId(m['msgId']);
    final oid = stringId(m['id']);
    if (mid != null) {
      m['msgId'] = mid;
    } else if (oid != null) {
      m['msgId'] = oid;
    }
    if (oid != null) {
      m['id'] = oid;
    }
    if (m['timestampMillis'] == null && m['timestamp'] is num) {
      m['timestampMillis'] = (m['timestamp'] as num).toInt();
    }
    return m;
  }

  static int? rowTimestampMillis(Map<String, dynamic> row) {
    final a = row['timestampMillis'];
    if (a is num) return a.toInt();
    final b = row['timestamp'];
    if (b is num) return b.toInt();
    return null;
  }

  /// `null` se não houver nenhum timestamp numérico (paridade com Kotlin).
  static int? maxTimestampMillis(List<Map<String, dynamic>> rows) {
    int? max;
    for (final row in rows) {
      final t = rowTimestampMillis(row);
      if (t != null && (max == null || t > max)) {
        max = t;
      }
    }
    return max;
  }

  /// [incomingNormalized] deve vir de [normalizeMessageRow]. Ordena por tempo; dedupe por `msgId`/`id`;
  /// mescla `recebida`/`visualizada` quando o servidor devolve a mesma mensagem.
  static List<Map<String, dynamic>> mergeCatchUp(
    List<Map<String, dynamic>> existing,
    List<Map<String, dynamic>> incomingNormalized,
  ) {
    String? rowKey(Map<String, dynamic> row) =>
        stringId(row['msgId']) ?? stringId(row['id']);

    bool sameLogicalMessage(Map<String, dynamic> a, Map<String, dynamic> b) {
      final am = stringId(a['msgId']);
      final bm = stringId(b['msgId']);
      final ai = stringId(a['id']);
      final bi = stringId(b['id']);
      if (am != null && am == bm) return true;
      if (ai != null && ai == bi) return true;
      if (am != null && am == bi) return true;
      if (bm != null && bm == ai) return true;
      return false;
    }

    final byId = <String, Map<String, dynamic>>{};
    for (final m in existing) {
      final id = rowKey(m);
      if (id != null && id.isNotEmpty) {
        byId[id] = m;
      }
    }
    for (final m in incomingNormalized) {
      MapEntry<String, Map<String, dynamic>>? found;
      for (final e in byId.entries) {
        if (sameLogicalMessage(e.value, m)) {
          found = e;
          break;
        }
      }
      if (found == null) {
        final newKey = rowKey(m);
        if (newKey != null && newKey.isNotEmpty) {
          byId[newKey] = m;
        }
      } else {
        final prev = Map<String, dynamic>.from(found.value);
        prev['recebida'] =
            deliveryTruthy(prev['recebida']) || deliveryTruthy(m['recebida']);
        prev['visualizada'] = deliveryTruthy(prev['visualizada']) ||
            deliveryTruthy(m['visualizada']);
        final nm = stringId(m['msgId']);
        final ni = stringId(m['id']);
        if (nm != null) prev['msgId'] = nm;
        if (ni != null) prev['id'] = ni;
        byId[found.key] = prev;
      }
    }
    final sorted = byId.values.toList()
      ..sort((a, b) {
        final ta = rowTimestampMillis(a) ?? 0;
        final tb = rowTimestampMillis(b) ?? 0;
        return ta.compareTo(tb);
      });
    return sorted;
  }

  Future<List<Map<String, dynamic>>> fetchMensagens(
    String chatId, {
    int? since,
    int? size,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      var uri = _u('/chat/sessoes/$chatId/messages');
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
        throw Exception(
            'messages HTTP ${res.statusCode}: ${res.body}');
      }
      return _parseMessagesBody(res.body);
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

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
        _u('/chat/sessoes/$chatId/messages'),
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

  Future<void> postDeliveryStatus({
    required String chatId,
    required String msgId,
    required String deliveryStatus,
    required String targetUserId,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      final res = await client.post(
        _u('/chat/sessoes/$chatId/delivery-status'),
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
            'delivery-status HTTP ${res.statusCode}: ${res.body}');
      }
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
    final row = chats.first;
    final id = row['id'] ?? row['chatId'];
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
      final id = decoded['id'] ?? decoded['chatId'];
      if (id == null) {
        throw Exception('POST /chat/sessoes sem campo id/chatId');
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
