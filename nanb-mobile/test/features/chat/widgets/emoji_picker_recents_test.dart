import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/recent_emoji_store.dart';
import 'package:nanb_chat/features/chat/widgets/emoji_picker_sheet.dart';
import 'package:nanb_chat/features/chat/widgets/emoji_tile.dart';

void main() {
  Future<void> pumpPanel(WidgetTester tester, RecentEmojiStore store) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: EmojiPickerPanel(
            controller: TextEditingController(),
            recentStore: store,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  RecentEmojiStore newStore() =>
      RecentEmojiStore(storage: SecureStorageInMemory());

  testWidgets('shows the recently used emoji', (tester) async {
    final store = newStore();
    await store.record('\u{1F950}');

    await pumpPanel(tester, store);

    expect(find.text('Recently used'), findsOneWidget);
  });

  testWidgets('has no recently used section before any pick', (tester) async {
    await pumpPanel(tester, newStore());

    expect(find.text('Recently used'), findsNothing);
  });

  testWidgets('a picked emoji is recorded', (tester) async {
    final store = newStore();
    await pumpPanel(tester, store);

    await tester.tap(find.widgetWithText(EmojiTile, '\u{1F600}'));
    await tester.pumpAndSettle();

    expect(await store.load(), ['\u{1F600}']);
  });

  testWidgets('can open on the stickers tab', (tester) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: EmojiPickerPanel(
            controller: TextEditingController(),
            onStickerSelected: (_) {},
            startOnStickers: true,
          ),
        ),
      ),
    ));

    final tabs = DefaultTabController.of(tester.element(find.byType(TabBar)));
    expect(tabs.index, 0);
  });
}
