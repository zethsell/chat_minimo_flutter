/// Evita `POST /chats/historico` e `POST /chats` a cada abertura da [ChatPage] no mesmo processo.
class ChatSessionCache {
  ChatSessionCache._();

  static final Map<String, String> _chatIdByKey = {};

  static String key({
    required String idCorreios,
    required List<String> codigosObjeto,
    String? carteiroId,
  }) {
    final sorted = [...codigosObjeto]..sort();
    return '$idCorreios|${sorted.join(',')}|${carteiroId ?? ''}';
  }

  static String? peekChatId(String key) => _chatIdByKey[key];

  static void rememberChatId(String key, String chatId) {
    if (chatId.isEmpty) return;
    _chatIdByKey[key] = chatId;
  }
}
