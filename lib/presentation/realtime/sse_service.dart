import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:chat_minimo_flutter/data/mappers/sse_payload_mapper.dart';
import 'package:chat_minimo_flutter/data/network/sse_http_client.dart';
import 'package:chat_minimo_flutter/presentation/realtime/chat_realtime_service.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Cliente SSE `GET /sse/stream?userId=` com reconexão, backoff e renovação periódica.
class SseService extends ChatRealtimeService {
  SseService(
    this.userId, {
    required this.baseUrl,
    this.sessionCookie,
  });

  final String userId;
  final String baseUrl;
  final String? sessionCookie;

  final http.Client _http = createSseHttpClient();
  int _gen = 0;
  bool _disposed = false;
  Timer? _retryTimer;
  Timer? _renewalTimer;
  int _retryAttempt = 0;
  final Map<String, int> _dedupeChatUpdateMillis = {};

  @override
  void connect() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _gen++;
    final g = _gen;
    connected = false;
    debugPrint('SSE connect $baseUrl/sse/stream?userId=$userId');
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
      final c = sessionCookie?.trim();
      if (c != null && c.isNotEmpty) {
        req.headers['Cookie'] = c;
      }
      final streamed = await _http.send(req);
      if (_disposed || g != _gen) return;
      if (streamed.statusCode != 200) {
        debugPrint('SSE HTTP ${streamed.statusCode}');
        return;
      }
      _retryAttempt = 0;
      connected = true;
      onStreamOpen?.call();
      _startRenewalTimerIfAbsent();
      await _readBody(streamed.stream, g);
    } catch (e, st) {
      debugPrint('SSE error: $e\n$st');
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
        debugPrint('SSE event $json');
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
    final result = SsePayloadMapper.parse(text, selfUserId: userId);
    switch (result) {
      case SseDispatchIgnored():
        return;
      case SseDispatchChatUpdate(:final update):
        final chatId = update.chatId;
        if (chatId.isNotEmpty) {
          final last = _dedupeChatUpdateMillis[chatId] ?? 0;
          if (!update.canonical && update.lastMessageMillis <= last + 5000) {
            return;
          }
          _dedupeChatUpdateMillis[chatId] = update.lastMessageMillis;
        }
        onChatUpdate?.call(update);
        return;
      case SseDispatchChatStatusChanged(:final event):
        onChatStatusChanged?.call(event);
        return;
      case SseDispatchMessageStatus(:final event):
        onMessageStatus?.call(event);
        return;
      case SseDispatchChatLine(:final message):
        onIncomingChatLine?.call(message);
        return;
      case SseDispatchRaw(:final text):
        onUnhandledMessage?.call(text);
        return;
    }
  }

  void _startRenewalTimerIfAbsent() {
    if (_renewalTimer != null || _disposed) return;
    _renewalTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      if (_disposed || !connected) return;
      debugPrint('SSE periodic refresh');
      connect();
    });
  }

  void _scheduleRetry() {
    if (_disposed) return;
    _retryTimer?.cancel();
    final exp = min(_retryAttempt, 8);
    final baseMs = min(60000, 500 * (1 << exp));
    final jitter = Random().nextInt(max(1, min(2000, baseMs ~/ 2 + 1)));
    _retryAttempt = min(_retryAttempt + 1, 20);
    _retryTimer = Timer(Duration(milliseconds: baseMs + jitter), () {
      if (!_disposed) {
        connect();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _gen++;
    _retryTimer?.cancel();
    _retryTimer = null;
    _renewalTimer?.cancel();
    _renewalTimer = null;
    connected = false;
    _http.close();
  }
}
