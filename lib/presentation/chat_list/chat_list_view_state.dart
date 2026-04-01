import 'package:chat_minimo_flutter/domain/entities/chat_detail.dart';

class ChatListViewState {
  const ChatListViewState({
    required this.loading,
    this.error,
    required this.rows,
  });

  final bool loading;
  final String? error;
  final List<ChatDetail> rows;

  factory ChatListViewState.initial() =>
      const ChatListViewState(loading: true, rows: []);

  ChatListViewState copyWith({
    bool? loading,
    String? error,
    List<ChatDetail>? rows,
  }) {
    return ChatListViewState(
      loading: loading ?? this.loading,
      error: error,
      rows: rows ?? this.rows,
    );
  }
}
