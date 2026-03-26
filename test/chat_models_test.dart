import 'package:chat_minimo_flutter/chat_models.dart';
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

  group('unreadForUserFromChatUpdate', () {
    test('otimista com mapa vazio não força substituição (null)', () {
      final ev = <String, dynamic>{
        'unreadCount': <String, dynamic>{},
      };
      expect(
        unreadForUserFromChatUpdate(ev, 'u1', canonical: false),
        isNull,
      );
    });

    test('canônico com mapa vazio usa 0 para usuário ausente', () {
      final ev = <String, dynamic>{
        'unreadCount': <String, dynamic>{},
      };
      expect(
        unreadForUserFromChatUpdate(ev, 'u1', canonical: true),
        0,
      );
    });

    test('canônico substitui pelo valor do mapa', () {
      final ev = <String, dynamic>{
        'unreadCount': <String, dynamic>{'u1': 3},
      };
      expect(
        unreadForUserFromChatUpdate(ev, 'u1', canonical: true),
        3,
      );
    });
  });

  group('previewFromChatUpdateEvent', () {
    test('prefere lastMessage (payload API)', () {
      expect(
        previewFromChatUpdateEvent({
          'lastMessage': 'hello',
          'lastMessageBody': 'ignored',
        }),
        'hello',
      );
    });
  });

  group('statusFromChatStatusChangedEvent', () {
    test('usa newStatus', () {
      expect(
        statusFromChatStatusChangedEvent({
          'newStatus': 'ARQUIVADO',
        }),
        'ARQUIVADO',
      );
    });
  });
}
