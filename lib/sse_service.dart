import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:chat_minimo_flutter/chat_realtime_service.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// SSE (`GET /sse/stream?userId=`) com reconexão. Implementa [ChatRealtimeService].
class SseService extends ChatRealtimeService {
  SseService(this.userId, {required this.baseUrl});

  final String userId;

  /// Base **HTTP** (ex.: `http://10.0.2.2:9091`).
  final String baseUrl;

  final http.Client _http = http.Client();
  int _gen = 0;
  bool _disposed = false;
  Timer? _retryTimer;
  final Map<String, int> _dedupeChatUpdateMillis = {};

  @override
  void connect() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _gen++;
    final g = _gen;
    connected = false;
    debugPrint('🔌 Conectando SSE: $baseUrl/sse/stream?userId=$userId');
    unawaited(_run(g));
  }

  Future<void> _run(int g) async {
    if (_disposed || g != _gen) return;
    try {
      final uri = Uri.parse(
        baseUrl.endsWith('/') ? '${baseUrl}sse/stream' : '$baseUrl/sse/stream',
      ).replace(queryParameters: {'userId': userId});
      final req = http.Request('GET', uri);
      req.headers['Accept'] = 'text/event-stream';
      final streamed = await _http.send(req);
      if (_disposed || g != _gen) return;
      if (streamed.statusCode != 200) {
        debugPrint('⚠️ SSE HTTP ${streamed.statusCode}');
        return;
      }
      connected = true;
      onStreamOpen?.call();
      await _readBody(streamed.stream, g);
    } catch (e, st) {
      debugPrint('❌ SSE erro: $e\n$st');
    } finally {
      if (!_disposed && g == _gen) {
        connected = false;
        _scheduleRetry();
      }
    }
  }

  Future<void> _readBody(Stream<List<int>> stream, int g) async {
    final dataBuf = StringBuffer();
    final lineCarry = StringBuffer();
    await for (final chunk in stream) {
      if (_disposed || g != _gen) break;
      lineCarry.write(utf8.decode(chunk, allowMalformed: true));
      while (true) {
        final raw = lineCarry.toString();
        final ix = raw.indexOf('\n');
        if (ix < 0) break;
        var line = raw.substring(0, ix);
        if (line.endsWith('\r')) {
          line = line.substring(0, line.length - 1);
        }
        lineCarry.clear();
        lineCarry.write(raw.substring(ix + 1));
        _handleSseLine(line, dataBuf);
      }
    }
  }

  void _handleSseLine(String line, StringBuffer dataBuf) {
    if (line.isEmpty) {
      if (dataBuf.isNotEmpty) {
        final json = dataBuf.toString();
        dataBuf.clear();
        debugPrint('📥 SSE evento → $json');
        _dispatchIncoming(json);
      }
      return;
    }
    if (line.startsWith(':')) return;
    if (line.startsWith('data:')) {
      final payload =
          line.length > 5 ? line.substring(5).trimLeft() : '';
      if (dataBuf.isNotEmpty) dataBuf.write('\n');
      dataBuf.write(payload);
    }
  }

  void _dispatchIncoming(String text) {
    try {
      final data = jsonDecode(text);
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        final t = map['type']?.toString().trim().toLowerCase();
        if (t == 'pong') {
          return;
        }
        if (t == 'chatupdate') {
          final canonical = map['canonical'] == true;
          final chatId = map['chatId']?.toString() ?? '';
          final lm = (map['lastMessageMillis'] is num)
              ? (map['lastMessageMillis'] as num).toInt()
              : 0;
          if (!canonical && chatId.isNotEmpty) {
            final last = _dedupeChatUpdateMillis[chatId] ?? 0;
            if (lm <= last + 5000) {
              return;
            }
          }
          if (chatId.isNotEmpty) {
            _dedupeChatUpdateMillis[chatId] = lm;
          }
          onChatUpdate?.call(map);
          return;
        }
        if (t == 'chatstatuschanged') {
          onChatStatusChanged?.call(map);
          return;
        }
        if (t == 'messagestatus') {
          onMessage?.call(text);
          return;
        }
        if (_looksLikeUserChatLine(map)) {
          onIncomingChatMap?.call(map);
        }
      }
    } catch (_) {
      /* cai para onMessage */
    }
    onMessage?.call(text);
  }

  static bool _looksLikeUserChatLine(Map<String, dynamic> map) {
    final t = map['type']?.toString().trim().toLowerCase();
    if (t != null && t.isNotEmpty) {
      if (t == 'pong' ||
          t == 'chatupdate' ||
          t == 'chatstatuschanged' ||
          t == 'messagestatus') {
        return false;
      }
    }
    final chatId = map['chatId']?.toString();
    if (chatId == null || chatId.isEmpty) return false;
    return map['sender'] != null;
  }

  void _scheduleRetry() {
    if (_disposed) return;
    _retryTimer?.cancel();
    final baseMs = 2000;
    final jitter = Random().nextInt(2000);
    _retryTimer = Timer(Duration(milliseconds: baseMs + jitter), () {
      if (!_disposed) {
        debugPrint('♻️ Reconectando SSE...');
        connect();
      }
    });
  }

  @override
  void sendMessage(Map<dynamic, dynamic> msg) {
    debugPrint('SSE: sendMessage ignorado (use REST /chat/sessoes/.../messages)');
  }

  @override
  void dispose() {
    _disposed = true;
    _gen++;
    _retryTimer?.cancel();
    _retryTimer = null;
    connected = false;
    _http.close();
  }
}
