class RealtimeChatUpdate {
  const RealtimeChatUpdate({
    required this.chatId,
    required this.canonical,
    required this.previewForCitizenInbox,
    required this.lastMessageMillis,
    this.statusOverride,
    this.unreadForSelf,
    this.peerLabel,
  });

  final String chatId;
  final bool canonical;
  final String previewForCitizenInbox;
  final int lastMessageMillis;
  final String? statusOverride;
  final int? unreadForSelf;
  final String? peerLabel;
}

class RealtimeChatStatusChanged {
  const RealtimeChatStatusChanged({
    required this.chatId,
    required this.newStatus,
  });

  final String chatId;
  final String newStatus;
}

class RealtimeMessageStatus {
  const RealtimeMessageStatus({
    this.chatId,
    this.msgId,
    this.deliveryStatus = '',
    this.recebida = false,
    this.visualizada = false,
  });

  final String? chatId;
  final String? msgId;
  final String deliveryStatus;
  final bool recebida;
  final bool visualizada;
}
