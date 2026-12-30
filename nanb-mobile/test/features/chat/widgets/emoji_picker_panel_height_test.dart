import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/widgets/emoji_picker_sheet.dart';

void main() {
  const searchTab = ValueKey('emoji-search-tab');

  Future<void> pumpPanel(WidgetTester tester, {double keyboardInset = 0}) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: EmojiPickerPanel(
            controller: TextEditingController(),
            keyboardInset: keyboardInset,
          ),
        ),
      ),
    ));
  }

  double panelHeight(WidgetTester tester) =>
      tester.getSize(find.byType(EmojiPickerPanel)).height;

  testWidgets('emoji categories use the keyboard-sized panel', (tester) async {
    await pumpPanel(tester);

    expect(panelHeight(tester), 300);
  });

  testWidgets('the sticker tab makes the panel taller', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: EmojiPickerPanel(
              controller: TextEditingController(),
              startOnStickers: true,
              onStickerSelected: (_) {},
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    expect(panelHeight(tester), 540);
  });

  testWidgets('the search tab makes the panel taller', (tester) async {
    await pumpPanel(tester);

    await tester.tap(find.byKey(searchTab));
    await tester.pumpAndSettle();

    expect(panelHeight(tester), 540);
  });

  testWidgets('the tall panel leaves room above an open keyboard',
      (tester) async {
    await pumpPanel(tester, keyboardInset: 450);

    await tester.tap(find.byKey(searchTab));
    await tester.pumpAndSettle();

    expect(panelHeight(tester), 230);
  });
}
