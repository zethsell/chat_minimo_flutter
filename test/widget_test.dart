import 'package:chat_minimo_flutter/presentation/pages/chat_list_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Chat list page builds', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ChatListPage(
          userId: 'u1',
          receiverId: 'r1',
          apiBaseUrl: 'http://127.0.0.1:9091',
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Conversas'), findsOneWidget);
  });
}
