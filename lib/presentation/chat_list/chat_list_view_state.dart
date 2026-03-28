import 'package:chat_minimo_flutter/domain/entities/chat_summary.dart';

/// Estado imutável exposto à UI da lista de conversas.
class ChatListViewState {
  const ChatListViewState({
    required this.loading,
    this.error,
    required this.rows,
  });

  final bool loading;
  final String? error;
  final List<ChatSummary> rows;

  /// Estado inicial antes do primeiro carregamento.
  factory ChatListViewState.initial() =>
      const ChatListViewState(loading: true, rows: []);

  ChatListViewState copyWith({
    bool? loading,
    String? error,
    List<ChatSummary>? rows,
  }) {
    return ChatListViewState(
      loading: loading ?? this.loading,
      error: error,
      rows: rows ?? this.rows,
    );
  }
}
