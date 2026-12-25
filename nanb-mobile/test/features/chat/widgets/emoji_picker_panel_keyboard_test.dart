import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/widgets/emoji_picker_sheet.dart';

void main() {
  const button = ValueKey('emoji-panel-keyboard');

  Future<void> pumpPanel(WidgetTester tester, {VoidCallback? onKeyboard}) {
    return tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: EmojiPickerPanel(
            controller: TextEditingController(),
            onKeyboard: onKeyboard,
          ),
        ),
      ),
    ));
  }

  testWidgets('the keyboard button asks for the keyboard', (tester) async {
    var asked = 0;
    await pumpPanel(tester, onKeyboard: () => asked++);

    await tester.tap(find.byKey(button));

    expect(asked, 1);
  });

  testWidgets('the keyboard button sits at the bottom left', (tester) async {
    await pumpPanel(tester, onKeyboard: () {});

    final panel = tester.getRect(find.byType(EmojiPickerPanel));
    final rect = tester.getRect(find.byKey(button));

    expect(
      rect.center.dx < panel.center.dx && rect.center.dy > panel.center.dy,
      isTrue,
    );
  });

  testWidgets('there is no keyboard button without a handler', (tester) async {
    await pumpPanel(tester);

    expect(find.byKey(button), findsNothing);
  });
}
