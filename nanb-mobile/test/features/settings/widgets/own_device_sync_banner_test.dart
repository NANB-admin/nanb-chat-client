import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/own_device_sync_progress.dart';
import 'package:nanb_chat/features/settings/widgets/own_device_sync_banner.dart';

Future<ValueNotifier<OwnDeviceSyncProgress?>> _pump(
    WidgetTester tester, OwnDeviceSyncProgress? initial) async {
  final progress = ValueNotifier<OwnDeviceSyncProgress?>(initial);
  addTearDown(progress.dispose);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: OwnDeviceSyncBanner(progress: progress)),
  ));
  return progress;
}

void main() {
  testWidgets('shows nothing while no hand-off is running', (tester) async {
    await _pump(tester, null);

    expect(find.text('Moving your chats to the new device'), findsNothing);
  });

  testWidgets('asks the user to keep the app open during a hand-off',
      (tester) async {
    await _pump(tester, const OwnDeviceSyncProgress(done: 1, total: 4));

    expect(find.text('Keep this app open until it finishes.'), findsOneWidget);
  });

  testWidgets('the bar shows how far the hand-off has got', (tester) async {
    await _pump(tester, const OwnDeviceSyncProgress(done: 1, total: 4));

    final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator));
    expect(bar.value, 0.25);
  });

  testWidgets('disappears when the hand-off finishes', (tester) async {
    final progress =
        await _pump(tester, const OwnDeviceSyncProgress(done: 1, total: 4));

    progress.value = null;
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
