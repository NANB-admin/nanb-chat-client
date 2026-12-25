import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/features/chat/widgets/chat_top_bar.dart';

void main() {
  Widget host(ChatTopBar bar) =>
      MaterialApp(theme: buildDarkTheme(), home: Scaffold(body: bar));

  testWidgets('the back button goes back', (tester) async {
    var backs = 0;
    await tester.pumpWidget(host(ChatTopBar(name: 'Bo', onBack: () => backs++)));

    await tester.tap(find.byTooltip('Back'));

    expect(backs, 1);
  });

  testWidgets('the video button places a video call', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
        host(ChatTopBar(name: 'Bo', onVideoCall: () => calls++)));

    await tester.tap(find.byTooltip('Video call'));

    expect(calls, 1);
  });

  testWidgets('the phone button places a voice call', (tester) async {
    var calls = 0;
    await tester.pumpWidget(host(ChatTopBar(name: 'Bo', onCall: () => calls++)));

    await tester.tap(find.byTooltip('Voice call'));

    expect(calls, 1);
  });

  testWidgets('the overflow menu runs the chosen action', (tester) async {
    var searches = 0;
    await tester.pumpWidget(host(ChatTopBar(
      name: 'Bo',
      menuActions: {'Search messages': () => searches++},
    )));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search messages'));
    await tester.pumpAndSettle();

    expect(searches, 1);
  });
}
