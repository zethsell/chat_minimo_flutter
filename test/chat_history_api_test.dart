import 'package:chat_minimo_flutter/data/dto/json_read.dart';
import 'package:chat_minimo_flutter/data/dto/message_row_dto.dart';
import 'package:chat_minimo_flutter/data/mappers/message_row_mapper.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_message.dart';
import 'package:chat_minimo_flutter/domain/services/message_merge_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MessageRowMapper.toEntity', () {
    test('deriva msgId de id e timestampMillis de timestamp', () {
      final out = MessageRowMapper.toEntity(
        MessageRowDto.decode(
          JsonRead.asObject({
            'id': 'x1',
            'timestamp': 42,
            'chatId': 'c',
            'sender': 's',
            'content': '',
          }),
        ),
      );
      expect(out.msgId, 'x1');
      expect(out.timestampMillis, 42);
      expect(out.recebida, false);
      expect(out.visualizada, false);
    });

    test('preserva msgId e timestampMillis existentes', () {
      final out = MessageRowMapper.toEntity(
        MessageRowDto.decode(
          JsonRead.asObject({
            'msgId': 'm99',
            'timestampMillis': 100,
            'timestamp': 1,
            'recebida': true,
            'chatId': 'c',
            'sender': 's',
            'content': '',
          }),
        ),
      );
      expect(out.msgId, 'm99');
      expect(out.timestampMillis, 100);
      expect(out.recebida, true);
    });
  });

  group('MessageMergeService.maxTimestampMillis', () {
    test('lista vazia retorna null', () {
      expect(MessageMergeService.maxTimestampMillis([]), isNull);
    });

    test('um único timestamp zero devolve 0', () {
      expect(
        MessageMergeService.maxTimestampMillis([
          ChatMessage(
            msgId: 'x',
            chatId: 'c',
            sender: 's',
            content: '',
            timestampMillis: 0,
          ),
        ]),
        0,
      );
    });
  });

  group('MessageMergeService.mergeCatchUp', () {
    test('dedupe por msgId e ordena por tempo', () {
      final existing = [
        ChatMessage(
          msgId: 'a',
          chatId: 'c',
          sender: 's',
          content: '',
          timestampMillis: 10,
        ),
      ];
      final incoming = [
        MessageRowMapper.toEntity(
          MessageRowDto.decode(
            JsonRead.asObject({
              'msgId': 'a',
              'timestampMillis': 99,
              'chatId': 'c',
              'sender': 's',
              'content': '',
            }),
          ),
        ),
        MessageRowMapper.toEntity(
          MessageRowDto.decode(
            JsonRead.asObject({
              'msgId': 'b',
              'timestampMillis': 5,
              'chatId': 'c',
              'sender': 's',
              'content': '',
            }),
          ),
        ),
      ];
      final merged = MessageMergeService.mergeCatchUp(existing, incoming);
      expect(merged.map((e) => e.msgId).toList(), ['b', 'a']);
      expect(
        merged.firstWhere((e) => e.msgId == 'a').timestampMillis,
        10,
      );
    });

    test('lista existente vazia retorna incoming ordenado', () {
      final incoming = [
        MessageRowMapper.toEntity(
          MessageRowDto.decode(
            JsonRead.asObject({
              'msgId': 'z',
              'timestampMillis': 20,
              'chatId': 'c',
              'sender': 's',
              'content': '',
            }),
          ),
        ),
        MessageRowMapper.toEntity(
          MessageRowDto.decode(
            JsonRead.asObject({
              'msgId': 'y',
              'timestampMillis': 10,
              'chatId': 'c',
              'sender': 's',
              'content': '',
            }),
          ),
        ),
      ];
      final merged = MessageMergeService.mergeCatchUp([], incoming);
      expect(merged.map((e) => e.msgId).toList(), ['y', 'z']);
    });

    test('duplicados no mesmo lote incoming mantêm o primeiro timestamp', () {
      final incoming = [
        MessageRowMapper.toEntity(
          MessageRowDto.decode(
            JsonRead.asObject({
              'msgId': 'x',
              'timestampMillis': 1,
              'chatId': 'c',
              'sender': 's',
              'content': '',
            }),
          ),
        ),
        MessageRowMapper.toEntity(
          MessageRowDto.decode(
            JsonRead.asObject({
              'msgId': 'x',
              'timestampMillis': 999,
              'chatId': 'c',
              'sender': 's',
              'content': '',
            }),
          ),
        ),
      ];
      final merged = MessageMergeService.mergeCatchUp([], incoming);
      expect(merged.length, 1);
      expect(merged.single.timestampMillis, 1);
    });
  });
}
