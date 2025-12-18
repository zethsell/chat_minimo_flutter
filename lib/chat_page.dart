import 'dart:convert';
import 'package:chat_minimo_flutter/web_socket_service.dart';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:flutter/material.dart';

class ChatPage extends StatefulWidget {
  final String userId;
  final String receiverId;

  ChatPage({required this.userId, required this.receiverId});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  late WebSocketService socket;
  List<Map<String, dynamic>> messages = [];
  final TextEditingController input = TextEditingController();
  final ScrollController scroll = ScrollController();

  @override
  void initState() {
    super.initState();

    socket = WebSocketService(widget.userId);

    socket.onMessage = (msg) {
      final data = jsonDecode(msg);
      setState(() {
        messages.add(data);
      });

      _scrollToBottom();
    };

    socket.connect();
  }

  void send() {
    if (input.text.trim().isEmpty) return;

    final message = {
      "msgId": null,
      "chatId": "test_chat",
      "sender": widget.userId,
      "receiver": widget.receiverId,
      "content": input.text,
      "timestamp": DateTime.now().millisecondsSinceEpoch,
      "ack": false,
    };

    socket.sendMessage(message);

    setState(() {
      messages.add(message);
    });

    input.clear();
    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(Duration(milliseconds: 100), () {
      if (scroll.hasClients) {
        scroll.animateTo(
          scroll.position.maxScrollExtent,
          duration: Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    socket.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea( // <- SAFEAREA AQUI!
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          title: Text("Chat - ${widget.receiverId}"),
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: scroll,
                padding: EdgeInsets.all(12),
                itemCount: messages.length,
                itemBuilder: (_, i) {
                  final msg = messages[i];
                  final isMine = msg["sender"] == widget.userId;

                  return Align(
                    alignment:
                    isMine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      padding: EdgeInsets.all(12),
                      margin: EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: isMine ? Colors.blue[300] : Colors.grey[300],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(msg["content"]),
                    ),
                  );
                },
              ),
            ),

            // Campo de texto seguro com teclado
            Padding(
              padding: EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      decoration: InputDecoration(
                        hintText: "Digite a mensagem...",
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onSubmitted: (_) => send(),
                    ),
                  ),
                  SizedBox(width: 8),
                  IconButton(
                    icon: Icon(Icons.send, color: Colors.blue),
                    onPressed: send,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}