import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';

/// Normalização e fusão de mensagens vindas da API (catch-up incremental).
abstract final class MessageMergeService {
  MessageMergeService._();

  /// Converte valores heterogéneos da API em texto de id estável.
  static String? stringId(Object? v) {
    if (v == null) return null;
    if (v is String) {
      final t = v.trim();
      return t.isEmpty ? null : t;
    }
    if (v is num) {
      final d = v.toDouble();
      if (d % 1 == 0) return d.toInt().toString();
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  /// Maior [ChatMessage.timestampMillis] da lista, ou `null` se vazio / inválido.
  static int? maxTimestampMillis(List<ChatMessage> rows) {
    int? max;
    for (final row in rows) {
      final t = row.timestampMillis;
      if (max == null || t > max) max = t;
    }
    return max;
  }

  /// Une [existing] com [incoming] já normalizadas: dedupe lógico, flags OR, ordenação por tempo.
  static List<ChatMessage> mergeCatchUp(
    List<ChatMessage> existing,
    List<ChatMessage> incomingNormalized,
  ) {
    String? rowKey(ChatMessage row) =>
        stringId(row.msgId) ?? stringId(row.serverId);

    bool sameLogicalMessage(ChatMessage a, ChatMessage b) {
      final am = stringId(a.msgId);
      final bm = stringId(b.msgId);
      final ai = stringId(a.serverId);
      final bi = stringId(b.serverId);
      if (am != null && am == bm) return true;
      if (ai != null && ai == bi) return true;
      if (am != null && am == bi) return true;
      if (bm != null && bm == ai) return true;
      return false;
    }

    final byId = <String, ChatMessage>{};
    for (final m in existing) {
      final id = rowKey(m);
      if (id != null && id.isNotEmpty) {
        byId[id] = m;
      }
    }
    for (final m in incomingNormalized) {
      MapEntry<String, ChatMessage>? found;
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
        final prev = found.value;
        byId[found.key] = prev.copyWith(
          recebida: prev.recebida || m.recebida,
          visualizada: prev.visualizada || m.visualizada,
          msgId: stringId(m.msgId) ?? prev.msgId,
          serverId: stringId(m.serverId) ?? prev.serverId,
        );
      }
    }
    final sorted = byId.values.toList()
      ..sort((a, b) => a.timestampMillis.compareTo(b.timestampMillis));
    return sorted;
  }
}
