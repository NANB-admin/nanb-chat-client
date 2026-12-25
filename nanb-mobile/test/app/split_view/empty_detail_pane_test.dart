import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/split_view/empty_detail_pane.dart';

void main() {
  testWidgets('the prompt is not underlined outside a Scaffold', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: EmptyDetailPane()));

    final prompt = tester.widget<RichText>(find.descendant(
      of: find.text('Select a chat to start messaging'),
      matching: find.byType(RichText),
    ));
    expect(prompt.text.style?.decoration, isNot(TextDecoration.underline));
  });
}
