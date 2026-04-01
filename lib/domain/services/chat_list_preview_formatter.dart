abstract final class ChatListPreviewFormatter {
  ChatListPreviewFormatter._();

  static String previewFromHistoricoRow({
    required String lastInboundFromCitizen,
    required String? lastMessageSender,
    required String lastMessage,
    required String myUserId,
  }) {
    if (lastInboundFromCitizen.isNotEmpty) return lastInboundFromCitizen;
    final lastSender = lastMessageSender;
    final last = lastMessage;
    if (lastSender != null && lastSender != myUserId) return last;
    return '';
  }
}
