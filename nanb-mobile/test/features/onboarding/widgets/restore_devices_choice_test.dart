import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/features/onboarding/widgets/restore_devices_choice.dart';

Widget _wrap(bool keep, ValueChanged<bool> onChanged) => MaterialApp(
      theme: buildLightTheme(),
      home: Scaffold(
        body: RestoreDevicesChoice(keepOtherDevices: keep, onChanged: onChanged),
      ),
    );

void main() {
  testWidgets('tapping "Replace all other devices" reports false',
      (tester) async {
    bool? picked;
    await tester.pumpWidget(_wrap(true, (v) => picked = v));
    await tester.tap(find.byKey(const ValueKey('restore-replace-devices')));
    expect(picked, isFalse);
  });

  testWidgets('tapping "Keep my other devices" reports true', (tester) async {
    bool? picked;
    await tester.pumpWidget(_wrap(false, (v) => picked = v));
    await tester.tap(find.byKey(const ValueKey('restore-keep-devices')));
    expect(picked, isTrue);
  });

  testWidgets('warns that replacing means chats will not come over',
      (tester) async {
    await tester.pumpWidget(_wrap(true, (_) {}));
    expect(find.textContaining('will NOT come over'), findsOneWidget);
  });
}
