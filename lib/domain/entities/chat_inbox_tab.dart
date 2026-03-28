/// Aba da caixa de entrada: conversas em andamento vs encerradas.
enum ChatInboxTab {
  ativos,
  historico,
}

/// Classifica [status] operacional nas abas [ChatInboxTab].
abstract final class ChatStatusBuckets {
  ChatStatusBuckets._();

  /// `true` se o status pertence à aba Histórico.
  static bool isHistorico(String status) {
    final s = status.toUpperCase();
    return s == 'RESOLVIDO' || s == 'ARQUIVADO' || s == 'FECHADO';
  }

  /// Indica se a linha com [status] deve aparecer na [tab] atual.
  static bool matchesTab(String status, ChatInboxTab tab) {
    final h = isHistorico(status);
    return tab == ChatInboxTab.historico ? h : !h;
  }
}
