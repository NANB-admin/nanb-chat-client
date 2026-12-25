import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/widgets/chat_composer.dart';

final _png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2]);

Future<void> _pump(
  WidgetTester tester, {
  required Future<Uint8List?> Function() reader,
  required List<String> pasted,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: ChatComposer(
        controller: TextEditingController(),
        onSend: () {},
        onPasteImage: (bytes, mime) => pasted.add(mime),
        readClipboardImageOverride: reader,
      ),
    ),
  ));
}

void main() {
  testWidgets('Ctrl+V with an image on the clipboard hands it to the host',
      (tester) async {
    final pasted = <String>[];
    await _pump(tester, reader: () async => _png, pasted: pasted);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(pasted, ['image/png']);
  });

  testWidgets('Ctrl+V with no clipboard image does not report an image',
      (tester) async {
    final pasted = <String>[];
    await _pump(tester, reader: () async => null, pasted: pasted);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(pasted, isEmpty);
  });
}
