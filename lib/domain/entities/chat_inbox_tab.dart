enum ChatInboxTab {
  ativos,
  historico,
}

abstract final class ChatStatusBuckets {
  ChatStatusBuckets._();

  static bool isHistorico(String status) {
    final s = status.toUpperCase();
    return s == 'RESOLVIDO' || s == 'ARQUIVADO' || s == 'FECHADO';
  }

  static bool matchesTab(String status, ChatInboxTab tab) {
    final h = isHistorico(status);
    return tab == ChatInboxTab.historico ? h : !h;
  }
}
