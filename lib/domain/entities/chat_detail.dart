class ChatDetail {
  const ChatDetail({
    required this.chatId,
    required this.idCorreios,
    required this.nomeCliente,
    required this.nomeCarteiro,
    this.clientAvatar,
    required this.codigosObjetos,
    required this.lastMessage,
    required this.lastMillis,
    required this.unread,
    required this.status,
  });

  final String chatId;
  final String idCorreios;
  final String nomeCliente;
  final String nomeCarteiro;
  final String? clientAvatar;
  final List<String> codigosObjetos;
  final String lastMessage;
  final int lastMillis;
  final int unread;
  final String status;

  ChatDetail copyWith({
    String? chatId,
    String? idCorreios,
    String? nomeCliente,
    String? nomeCarteiro,
    String? clientAvatar,
    List<String>? codigosObjetos,
    String? lastMessage,
    int? lastMillis,
    int? unread,
    String? status,
  }) {
    return ChatDetail(
      chatId: chatId ?? this.chatId,
      idCorreios: idCorreios ?? this.idCorreios,
      nomeCliente: nomeCliente ?? this.nomeCliente,
      nomeCarteiro: nomeCarteiro ?? this.nomeCarteiro,
      clientAvatar: clientAvatar ?? this.clientAvatar,
      codigosObjetos: codigosObjetos ?? this.codigosObjetos,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMillis: lastMillis ?? this.lastMillis,
      unread: unread ?? this.unread,
      status: status ?? this.status,
    );
  }
}

String chatListDisplayTitle(ChatDetail chat) {
  if (chat.nomeCliente.isNotEmpty) return chat.nomeCliente;
  if (chat.idCorreios.isNotEmpty) return chat.idCorreios;
  if (chat.chatId.length >= 8) return chat.chatId.substring(0, 8);
  return chat.chatId;
}
