import 'dart:async';

import 'package:chat_minimo_flutter/core/network/cookie_http_client.dart';
import 'package:chat_minimo_flutter/data/local/chat_auth_store.dart';
import 'package:chat_minimo_flutter/presentation/pages/chat_list_page.dart';
import 'package:chat_minimo_flutter/presentation/pages/login_page.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const String _demoHostFromEnv = String.fromEnvironment('DEMO_HOST', defaultValue: '');
const String _proxyPort = String.fromEnvironment('PROXY_PORT', defaultValue: '9091');

String _defaultProxyBase() {
  if (_demoHostFromEnv.isNotEmpty) {
    return 'http://$_demoHostFromEnv:$_proxyPort';
  }
  return 'https://proxyapphom.correios.com.br';
}

/// Raiz Material: login local ou lista de conversas após bootstrap de [ChatAuthStore].
class ChatMinimoApp extends StatefulWidget {
  const ChatMinimoApp({super.key});

  @override
  State<ChatMinimoApp> createState() => _ChatMinimoAppState();
}

class _ChatMinimoAppState extends State<ChatMinimoApp> {
  static const String _matriculaCarteiroDemo = 'matricula_123';

  late final String _defaultBase;
  bool _ready = false;
  ChatAuthSnapshot? _auth;
  http.Client? _httpClient;

  @override
  void initState() {
    super.initState();
    _defaultBase = _defaultProxyBase();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    final snap = await ChatAuthStore.load();
    http.Client? client;
    if (snap != null) {
      client = CookieHttpClient(
        http.Client(),
        cookieHeader: snap.cookieHeader,
      );
    }
    if (!mounted) return;
    setState(() {
      _auth = snap;
      _httpClient = client;
      _ready = true;
    });
  }

  Future<void> _onLoggedIn(String cookie, String usuario, String base) async {
    await ChatAuthStore.save(
      cookieHeader: cookie,
      usuario: usuario,
      apiBaseUrl: base,
    );
    _httpClient?.close();
    _httpClient = CookieHttpClient(http.Client(), cookieHeader: cookie);
    if (!mounted) return;
    setState(() {
      _auth = ChatAuthSnapshot(
        cookieHeader: cookie,
        usuario: usuario,
        baseUrl: base,
      );
    });
  }

  Future<void> _onLogout() async {
    _httpClient?.close();
    _httpClient = null;
    await ChatAuthStore.clear();
    if (!mounted) return;
    setState(() => _auth = null);
  }

  @override
  void dispose() {
    _httpClient?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const MaterialApp(
        home: Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final auth = _auth;
    final home = auth == null
        ? LoginPage(
            defaultBaseUrl: _defaultBase,
            onSuccess: _onLoggedIn,
          )
        : ChatListPage(
            userId: auth.usuario,
            receiverId: _matriculaCarteiroDemo,
            apiBaseUrl: auth.baseUrl ?? _defaultBase,
            codigosObjeto: const ['AN123456789BR'],
            httpClient: _httpClient,
            sessionCookie: auth.cookieHeader,
            onLogout: _onLogout,
          );

    return MaterialApp(home: home);
  }
}
