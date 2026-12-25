import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/widgets/emoji_search_view.dart';

void main() {
  Future<void> pumpView(WidgetTester tester, ValueChanged<String> onTap) {
    return tester.pumpWidget(MaterialApp(
      home: Scaffold(body: EmojiSearchView(onTap: onTap)),
    ));
  }

  testWidgets('tapping a search result picks that emoji', (tester) async {
    String? picked;
    await pumpView(tester, (e) => picked = e);

    await tester.enterText(find.byType(TextField), 'pizza');
    await tester.pump();
    await tester.tap(find.text('🍕'));

    expect(picked, '🍕');
  });

  testWidgets('says so when nothing matches', (tester) async {
    await pumpView(tester, (_) {});

    await tester.enterText(find.byType(TextField), 'zzqqxx');
    await tester.pump();

    expect(find.text('No emoji found'), findsOneWidget);
  });
}
