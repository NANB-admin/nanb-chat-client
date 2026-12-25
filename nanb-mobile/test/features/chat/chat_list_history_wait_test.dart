import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/features/chat/widgets/chat_list_loading.dart';
import 'package:nanb_chat/features/chat/widgets/history_wait_notice.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(theme: buildLightTheme(), home: Scaffold(body: child)));

  testWidgets('the history wait can be skipped', (tester) async {
    var skipped = 0;
    await pump(tester, HistoryWaitNotice(onContinue: () => skipped++));

    await tester.tap(find.text('Continue without history'));

    expect(skipped, 1);
  });

  testWidgets('the history wait does not claim the device was just linked',
      (tester) async {
    await pump(tester, HistoryWaitNotice(onContinue: () {}));

    expect(find.textContaining('just linked'), findsNothing);
  });

  testWidgets('a failed load offers a retry', (tester) async {
    var retried = 0;
    await pump(
        tester, ChatListLoading(failed: true, onRetry: () => retried++));

    await tester.tap(find.text('Retry'));

    expect(retried, 1);
  });

  testWidgets('a normal load shows no retry', (tester) async {
    await pump(tester, ChatListLoading(failed: false, onRetry: () {}));

    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a load that never finishes stops being a bare spinner',
      (tester) async {
    await pump(tester, ChatListLoading(failed: false, onRetry: () {}));

    await tester.pump(const Duration(seconds: 31));

    expect(find.text('Retry'), findsOneWidget);
  });
}
