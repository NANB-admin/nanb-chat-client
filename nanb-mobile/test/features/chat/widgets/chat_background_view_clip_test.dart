import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/widgets/chat_background_view.dart';
import 'package:nanb_chat/features/settings/models/chat_background.dart';

void main() {
  testWidgets('keeps the pattern inside its own bounds', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: ChatBackgroundView(
        background: ChatBackground.nanb,
        customPath: '',
        child: SizedBox.expand(),
      ),
    ));
    expect(
      find.ancestor(
        of: find.descendant(
          of: find.byType(ChatBackgroundView),
          matching: find.byType(CustomPaint),
        ),
        matching: find.descendant(
          of: find.byType(ChatBackgroundView),
          matching: find.byType(ClipRect),
        ),
      ),
      findsWidgets,
    );
  });
}
