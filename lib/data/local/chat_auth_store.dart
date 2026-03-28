import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Credenciais persistidas após login local (cookie + utilizador + URL base).
class ChatAuthSnapshot {
  const ChatAuthSnapshot({
    required this.cookieHeader,
    required this.usuario,
    this.baseUrl,
  });

  final String cookieHeader;
  final String usuario;
  final String? baseUrl;
}

/// Lê e grava [ChatAuthSnapshot] em [SharedPreferences].
abstract final class ChatAuthStore {
  ChatAuthStore._();

  static const _kCookie = 'chat_proxy_session_cookie';
  static const _kUsuario = 'chat_proxy_usuario';
  static const _kBaseUrl = 'chat_proxy_base_url';

  static Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } on MissingPluginException catch (e, st) {
      debugPrint('ChatAuthStore: $e\n$st');
      return null;
    }
  }

  /// Devolve a sessão guardada ou `null` se não existir.
  static Future<ChatAuthSnapshot?> load() async {
    final p = await _prefs();
    if (p == null) return null;
    final cookie = p.getString(_kCookie)?.trim() ?? '';
    final usuario = p.getString(_kUsuario)?.trim() ?? '';
    if (cookie.isEmpty || usuario.isEmpty) return null;
    final base = p.getString(_kBaseUrl)?.trim();
    return ChatAuthSnapshot(
      cookieHeader: cookie,
      usuario: usuario,
      baseUrl: (base != null && base.isNotEmpty) ? base : null,
    );
  }

  /// Persiste cookie, utilizador e URL da API.
  static Future<void> save({
    required String cookieHeader,
    required String usuario,
    required String apiBaseUrl,
  }) async {
    final p = await _prefs();
    if (p == null) return;
    await p.setString(_kCookie, cookieHeader);
    await p.setString(_kUsuario, usuario);
    await p.setString(_kBaseUrl, apiBaseUrl.trim());
  }

  /// Remove todos os campos de sessão.
  static Future<void> clear() async {
    final p = await _prefs();
    if (p == null) return;
    await p.remove(_kCookie);
    await p.remove(_kUsuario);
    await p.remove(_kBaseUrl);
  }
}
