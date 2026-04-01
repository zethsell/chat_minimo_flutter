typedef JsonObject = Map<String, Object?>;

abstract final class JsonRead {
  JsonRead._();

  static JsonObject asObject(Object? decoded) {
    if (decoded is Map) {
      return Map<String, Object?>.from(
        decoded.map((k, v) => MapEntry(k.toString(), v)),
      );
    }
    throw FormatException('JSON root is not an object', decoded);
  }

  static List<JsonObject> asObjectList(Object? decoded) {
    if (decoded is List) {
      final out = <JsonObject>[];
      for (final e in decoded) {
        if (e is Map) {
          out.add(asObject(e));
        }
      }
      return out;
    }
    return [];
  }

  static List<JsonObject> listFromRootOrContent(Object? decoded) {
    if (decoded is List) {
      return asObjectList(decoded);
    }
    if (decoded is Map) {
      final m = asObject(decoded);
      final c = m['content'];
      if (c is List) {
        return asObjectList(c);
      }
    }
    return [];
  }

  static String? string(Object? v) {
    if (v == null) return null;
    if (v is String) {
      final t = v.trim();
      return t.isEmpty ? null : t;
    }
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static int intValue(Object? v) {
    if (v is num) return v.toInt();
    if (v != null) {
      final p = int.tryParse(v.toString());
      if (p != null) return p;
    }
    return 0;
  }

  static int intFromHistorico(JsonObject c, String k, [String? detKey]) {
    final v = c[k];
    if (v is num) return v.toInt();
    if (v != null) {
      final p = int.tryParse(v.toString());
      if (p != null) return p;
    }
    if (detKey != null) {
      final det = childObject(c['detalhes']);
      if (det != null) {
        final d = det[detKey];
        if (d is num) return d.toInt();
        if (d != null) return int.tryParse(d.toString()) ?? 0;
      }
    }
    return 0;
  }

  static bool boolValue(Object? v) {
    if (v == true) return true;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.trim().toLowerCase();
      return s == 'true' || s == '1';
    }
    return false;
  }

  static JsonObject? childObject(Object? v) {
    if (v is Map) return asObject(v);
    return null;
  }
}
