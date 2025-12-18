import 'package:chat_minimo_flutter/chat_page.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(MaterialApp(
    home: ChatPage(
      userId: "flutter_123",
      receiverId: "kotlin_123",
    ),
  ));
}