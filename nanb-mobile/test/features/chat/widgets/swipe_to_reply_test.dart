import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/widgets/swipe_to_reply.dart';

void main() {
  late List<String> haptics;
  late int replies;

  Future<void> pumpRow(WidgetTester tester) async {
    haptics = [];
    replies = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add('${call.arguments}');
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SwipeToReply(
          swipeKey: const ValueKey('row'),
          onReply: () => replies++,
          background: const SizedBox(),
          child: const SizedBox(width: 400, height: 60, child: Text('hello')),
        ),
      ),
    ));
  }

  testWidgets('a light tick plays as soon as the swipe is far enough to reply',
      (tester) async {
    await pumpRow(tester);

    final finger = await tester.startGesture(tester.getCenter(find.text('hello')));
    await finger.moveBy(const Offset(40, 0));
    await finger.moveBy(const Offset(300, 0));
    await tester.pump();

    expect(haptics, ['HapticFeedbackType.selectionClick']);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('releasing a completed swipe does not tick a second time',
      (tester) async {
    await pumpRow(tester);

    await tester.drag(find.text('hello'), const Offset(400, 0));
    await tester.pumpAndSettle();

    expect(haptics, hasLength(1));
  });

  testWidgets('a quick flick that replies also ticks', (tester) async {
    await pumpRow(tester);

    await tester.fling(find.text('hello'), const Offset(100, 0), 2000);
    await tester.pumpAndSettle();

    expect(haptics, hasLength(1));
  });

  testWidgets('a swipe too short to reply stays silent', (tester) async {
    await pumpRow(tester);

    await tester.timedDrag(find.text('hello'), const Offset(60, 0),
        const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(haptics, isEmpty);
  });

  testWidgets('a completed swipe replies', (tester) async {
    await pumpRow(tester);

    await tester.drag(find.text('hello'), const Offset(400, 0));
    await tester.pumpAndSettle();

    expect(replies, 1);
  });
}
