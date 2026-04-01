import 'dart:async';

import 'package:chat_minimo_flutter/data/datasources/chat_remote_data_source.dart';
import 'package:chat_minimo_flutter/data/repositories/chat_repository_impl.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_inbox_tab.dart';
import 'package:chat_minimo_flutter/domain/entities/chat_detail.dart';
import 'package:chat_minimo_flutter/presentation/chat_list/chat_list_controller.dart';
import 'package:chat_minimo_flutter/presentation/chat_list/chat_list_view_state.dart';
import 'package:chat_minimo_flutter/presentation/pages/chat_page.dart';
import 'package:chat_minimo_flutter/presentation/realtime/sse_service.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class ChatListPage extends StatefulWidget {
  const ChatListPage({
    super.key,
    required this.userId,
    required this.receiverId,
    required this.apiBaseUrl,
    this.codigosObjeto = const [],
    this.httpClient,
    this.sessionCookie,
    this.onLogout,
  });

  final String userId;
  final String receiverId;
  final String apiBaseUrl;
  final List<String> codigosObjeto;
  final http.Client? httpClient;
  final String? sessionCookie;
  final VoidCallback? onLogout;

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage>
    with SingleTickerProviderStateMixin {
  static const _tabs = ChatInboxTab.values;
  static const _tabTitles = ['Ativos', 'Histórico'];

  late final ChatRemoteDataSource _remote;
  late final ChatListController _listController;
  late final SseService _sse;
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(_onTabChanged);

    _remote = ChatRemoteDataSource(
      apiBaseUrl: widget.apiBaseUrl,
      httpClient: widget.httpClient,
    );
    final repo = ChatRepositoryImpl(_remote);
    _listController = ChatListController(
      userId: widget.userId,
      receiverId: widget.receiverId,
      repository: repo,
      codigosObjeto: widget.codigosObjeto,
    );

    _sse = SseService(
      widget.userId,
      baseUrl: widget.apiBaseUrl,
      sessionCookie: widget.sessionCookie,
    );
    _sse.onChatUpdate = _listController.applyChatUpdate;
    _sse.onChatStatusChanged = _listController.applyChatStatusChanged;
    _sse.onIncomingChatLine = _listController.applyIncomingChatMessage;
    _reattachSseListStreamOpen();
    _sse.connect();
    unawaited(_listController.load());
  }

  void _reattachSseListStreamOpen() {
    _sse.onStreamOpen = () {
      unawaited(_listController.load(showSpinner: false));
    };
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    setState(() {});
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _listController.dispose();
    _sse.onChatUpdate = null;
    _sse.onChatStatusChanged = null;
    _sse.onIncomingChatLine = null;
    _sse.dispose();
    super.dispose();
  }

  String _formatTime(int millis) {
    if (millis <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(millis);
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return '$h:$m';
    }
    return '${dt.day}/${dt.month}';
  }

  void _openChat(ChatDetail row) {
    final repo = ChatRepositoryImpl(
      ChatRemoteDataSource(
        apiBaseUrl: widget.apiBaseUrl,
        httpClient: widget.httpClient,
      ),
    );
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(
          userId: widget.userId,
          receiverId: widget.receiverId,
          repository: repo,
          sseBaseUrl: widget.apiBaseUrl,
          codigosObjeto: widget.codigosObjeto,
          sessionCookie: widget.sessionCookie,
          sharedSocket: _sse,
          listController: _listController,
          initialChatId: row.chatId,
          reattachListSseHandler: _reattachSseListStreamOpen,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tab = _tabs[_tabController.index];
    return StreamBuilder<ChatListViewState>(
      stream: _listController.state$,
      initialData: _listController.current,
      builder: (context, snap) {
        final state = snap.data ?? ChatListViewState.initial();
        final filtered = _listController.filtered(tab);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Conversas'),
            actions: [
              if (widget.onLogout != null)
                IconButton(
                  icon: const Icon(Icons.logout),
                  tooltip: 'Sair',
                  onPressed: widget.onLogout,
                ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: state.loading
                    ? null
                    : () => unawaited(_listController.load()),
              ),
            ],
            bottom: TabBar(
              controller: _tabController,
              tabs: List.generate(_tabs.length, (i) {
                final count = _listController.countForTab(_tabs[i]);
                return Tab(text: '${_tabTitles[i]} ($count)');
              }),
            ),
          ),
          body: state.loading
              ? const Center(child: CircularProgressIndicator())
              : state.error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          state.error!,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => _listController.load(),
                      child: filtered.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                SizedBox(height: 120),
                                Center(child: Text('Nenhuma conversa')),
                              ],
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, i) {
                                final row = filtered[i];
                                final title = chatListDisplayTitle(row);
                                final initial = title.isNotEmpty
                                    ? title[0].toUpperCase()
                                    : '?';
                                final boldUnread = row.unread > 0;
                                final subtitleText = row.lastMessage.isEmpty
                                    ? 'Sem mensagens'
                                    : row.lastMessage;
                                return ListTile(
                                  leading: CircleAvatar(child: Text(initial)),
                                  title: Text(
                                    title,
                                    style: TextStyle(
                                      fontWeight: boldUnread
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                  subtitle: Text(
                                    subtitleText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: boldUnread
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        _formatTime(row.lastMillis),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                      if (row.unread > 0)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 4),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.green,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              row.unread > 99
                                                  ? '99+'
                                                  : '${row.unread}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  onTap: () => _openChat(row),
                                );
                              },
                            ),
                    ),
        );
      },
    );
  }
}
