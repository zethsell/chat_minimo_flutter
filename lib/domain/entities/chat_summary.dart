/// Resumo de uma conversa na lista (domínio).
class ChatSummary {
  const ChatSummary({
    required this.id,
    required this.peerLabel,
    required this.preview,
    required this.lastMillis,
    required this.unread,
    required this.status,
  });

  final String id;
  final String peerLabel;
  final String preview;
  final int lastMillis;
  final int unread;
  final String status;

  ChatSummary copyWith({
    String? peerLabel,
    String? preview,
    int? lastMillis,
    int? unread,
    String? status,
  }) {
    return ChatSummary(
      id: id,
      peerLabel: peerLabel ?? this.peerLabel,
      preview: preview ?? this.preview,
      lastMillis: lastMillis ?? this.lastMillis,
      unread: unread ?? this.unread,
      status: status ?? this.status,
    );
  }
}
