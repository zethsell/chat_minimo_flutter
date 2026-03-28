import 'package:chat_minimo_flutter/data/dto/chat_status_changed_dto.dart';
import 'package:chat_minimo_flutter/data/dto/chat_update_event_dto.dart';
import 'package:chat_minimo_flutter/data/dto/json_read.dart';
import 'package:chat_minimo_flutter/data/mappers/realtime_event_mapper.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_inbox_tab.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChatStatusBuckets', () {
    test('histórico: RESOLVIDO, ARQUIVADO, FECHADO', () {
      expect(ChatStatusBuckets.isHistorico('RESOLVIDO'), isTrue);
      expect(ChatStatusBuckets.isHistorico('ARQUIVADO'), isTrue);
      expect(ChatStatusBuckets.isHistorico('FECHADO'), isTrue);
    });

    test('ativos: ABERTO e AGUARDANDO', () {
      expect(ChatStatusBuckets.isHistorico('ABERTO'), isFalse);
      expect(ChatStatusBuckets.isHistorico('AGUARDANDO'), isFalse);
      expect(
        ChatStatusBuckets.matchesTab('ABERTO', ChatInboxTab.ativos),
        isTrue,
      );
      expect(
        ChatStatusBuckets.matchesTab('RESOLVIDO', ChatInboxTab.historico),
        isTrue,
      );
    });
  });

  group('RealtimeEventMapper.unreadForSelf', () {
    test('otimista com mapa vazio não força substituição (null)', () {
      final dto = ChatUpdateEventDto.tryParse(
        JsonRead.asObject({
          'chatId': 'c',
          'unreadCount': <String, dynamic>{},
        }),
      )!;
      expect(
        RealtimeEventMapper.unreadForSelf(dto, 'u1', canonical: false),
        isNull,
      );
    });

    test('canônico com mapa vazio usa 0 para usuário ausente', () {
      final dto = ChatUpdateEventDto.tryParse(
        JsonRead.asObject({
          'chatId': 'c',
          'unreadCount': <String, dynamic>{},
          'canonical': true,
        }),
      )!;
      expect(
        RealtimeEventMapper.unreadForSelf(dto, 'u1', canonical: true),
        0,
      );
    });

    test('canônico substitui pelo valor do mapa', () {
      final dto = ChatUpdateEventDto.tryParse(
        JsonRead.asObject({
          'chatId': 'c',
          'unreadCount': <String, dynamic>{'u1': 3},
          'canonical': true,
        }),
      )!;
      expect(
        RealtimeEventMapper.unreadForSelf(dto, 'u1', canonical: true),
        3,
      );
    });
  });

  group('RealtimeEventMapper.previewForCitizenInbox', () {
    test('usa lastMessage quando o remetente não é o próprio utilizador', () {
      final dto = ChatUpdateEventDto.tryParse(
        JsonRead.asObject({
          'chatId': 'c',
          'lastMessage': 'hello',
          'lastMessageBody': 'ignored',
          'lastMessageSender': 'cart',
        }),
      )!;
      expect(
        RealtimeEventMapper.previewForCitizenInbox(dto, 'self'),
        'hello',
      );
    });
  });

  group('ChatStatusChangedDto', () {
    test('usa newStatus', () {
      final dto = ChatStatusChangedDto.tryParse(
        JsonRead.asObject({'chatId': 'x', 'newStatus': 'ARQUIVADO'}),
      );
      expect(dto?.newStatus, 'ARQUIVADO');
    });
  });
}
