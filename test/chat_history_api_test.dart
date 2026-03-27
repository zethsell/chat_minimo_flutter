import 'package:chat_minimo_flutter/chat_history_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChatHistoryApi.normalizeMessageRow', () {
    test('deriva msgId de id e timestampMillis de timestamp', () {
      final out = ChatHistoryApi.normalizeMessageRow({
        'id': 'x1',
        'timestamp': 42,
      });
      expect(out['msgId'], 'x1');
      expect(out['timestampMillis'], 42);
      expect(out['recebida'], false);
      expect(out['visualizada'], false);
    });

    test('preserva msgId e timestampMillis existentes', () {
      final out = ChatHistoryApi.normalizeMessageRow({
        'msgId': 'm99',
        'timestampMillis': 100,
        'timestamp': 1,
        'recebida': true,
      });
      expect(out['msgId'], 'm99');
      expect(out['timestampMillis'], 100);
      expect(out['recebida'], true);
    });
  });

  group('ChatHistoryApi.maxTimestampMillis', () {
    test('lista vazia retorna null', () {
      expect(ChatHistoryApi.maxTimestampMillis([]), isNull);
    });

    test('sem timestamps numéricos retorna null', () {
      expect(
        ChatHistoryApi.maxTimestampMillis([
          {'msgId': 'x'},
        ]),
        isNull,
      );
    });
  });

  group('ChatHistoryApi.mergeCatchUp', () {
    test('dedupe por msgId e ordena por tempo', () {
      final existing = [
        <String, dynamic>{'msgId': 'a', 'timestampMillis': 10},
      ];
      final incoming = [
        ChatHistoryApi.normalizeMessageRow({
          'msgId': 'a',
          'timestampMillis': 99,
        }),
        ChatHistoryApi.normalizeMessageRow({
          'msgId': 'b',
          'timestampMillis': 5,
        }),
      ];
      final merged = ChatHistoryApi.mergeCatchUp(existing, incoming);
      expect(merged.map((e) => e['msgId']).toList(), ['b', 'a']);
      expect(merged.firstWhere((e) => e['msgId'] == 'a')['timestampMillis'], 10);
    });

    test('lista existente vazia retorna incoming ordenado', () {
      final incoming = [
        ChatHistoryApi.normalizeMessageRow({
          'msgId': 'z',
          'timestampMillis': 20,
        }),
        ChatHistoryApi.normalizeMessageRow({
          'msgId': 'y',
          'timestampMillis': 10,
        }),
      ];
      final merged = ChatHistoryApi.mergeCatchUp([], incoming);
      expect(merged.map((e) => e['msgId']).toList(), ['y', 'z']);
    });

    test('duplicados no mesmo lote incoming mantêm o primeiro timestamp', () {
      final incoming = [
        ChatHistoryApi.normalizeMessageRow({
          'msgId': 'x',
          'timestampMillis': 1,
        }),
        ChatHistoryApi.normalizeMessageRow({
          'msgId': 'x',
          'timestampMillis': 999,
        }),
      ];
      final merged = ChatHistoryApi.mergeCatchUp([], incoming);
      expect(merged.length, 1);
      expect(merged.single['timestampMillis'], 1);
    });
  });
}
