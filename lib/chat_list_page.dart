import 'dart:async';

import 'package:chat_minimo_flutter/chat_list_notifier.dart';
import 'package:chat_minimo_flutter/chat_models.dart';
import 'package:chat_minimo_flutter/chat_page.dart';
import 'package:chat_minimo_flutter/chat_realtime_service.dart';
import 'package:chat_minimo_flutter/sse_service.dart';
import 'package:flutter/material.dart';

class ChatListPage extends StatefulWidget {
  const ChatListPage({
    super.key,
    /// idCorreios do usuário deste app (demo cidadão: mesmo valor no SSE `?userId=` e no POST historico).
    required this.userId,
    /// Matrícula / outro lado da conversa no envio de mensagens (`receiver`); usado no cache de sessão.
    required this.receiverId,
    required this.apiBaseUrl,
    this.codigosObjeto = const [],
  });

  final String userId;
  final String receiverId;
  final String apiBaseUrl;
  final List<String> codigosObjeto;

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage>
    with SingleTickerProviderStateMixin {
  static const _tabs = ChatInboxTab.values;
  static const _tabTitles = ['Ativos', 'Histórico'];

  late final ChatRealtimeService _socket;
  late final ChatListNotifier _listNotifier;
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(_onTabChanged);

    _listNotifier = ChatListNotifier(
      userId: widget.userId,
      receiverId: widget.receiverId,
      apiBaseUrl: widget.apiBaseUrl,
      codigosObjeto: widget.codigosObjeto,
    );
    _listNotifier.addListener(_onListChanged);

    _socket = SseService(widget.userId, baseUrl: widget.apiBaseUrl);
    _socket.onChatUpdate = _listNotifier.applyChatUpdate;
    _socket.onChatStatusChanged = _listNotifier.applyChatStatusChanged;
    _socket.onIncomingChatMap = _listNotifier.applyIncomingChatMessage;
    _reattachSseListStreamOpen();
    _socket.connect();
    _listNotifier.load();
  }

  void _reattachSseListStreamOpen() {
    _socket.onStreamOpen = () {
      unawaited(_listNotifier.load(showSpinner: false));
    };
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    setState(() {});
  }

  void _onListChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _listNotifier.removeListener(_onListChanged);
    _listNotifier.dispose();
    _socket.onChatUpdate = null;
    _socket.onChatStatusChanged = null;
    _socket.onIncomingChatMap = null;
    _socket.dispose();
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

  void _openChat(ChatSummary row) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(
          userId: widget.userId,
          receiverId: widget.receiverId,
          apiBaseUrl: widget.apiBaseUrl,
          codigosObjeto: widget.codigosObjeto,
          sharedSocket: _socket,
          listNotifier: _listNotifier,
          initialChatId: row.id,
          reattachListSseHandler: _reattachSseListStreamOpen,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tab = _tabs[_tabController.index];
    final filtered = _listNotifier.filtered(tab);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Conversas'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _listNotifier.loading ? null : () => _listNotifier.load(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: List.generate(_tabs.length, (i) {
            final count = _listNotifier.countForTab(_tabs[i]);
            return Tab(text: '${_tabTitles[i]} ($count)');
          }),
        ),
      ),
      body: _listNotifier.loading
          ? const Center(child: CircularProgressIndicator())
          : _listNotifier.error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _listNotifier.error!,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _listNotifier.load(),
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
                            final initial = row.peerLabel.isNotEmpty
                                ? row.peerLabel[0].toUpperCase()
                                : '?';
                            final boldUnread = row.unread > 0;
                            return ListTile(
                              leading: CircleAvatar(child: Text(initial)),
                              title: Text(
                                row.peerLabel,
                                style: TextStyle(
                                  fontWeight: boldUnread
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                              subtitle: Text(
                                row.preview,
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
  }
}
