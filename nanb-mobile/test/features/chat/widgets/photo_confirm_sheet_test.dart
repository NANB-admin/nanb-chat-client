import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/widgets/photo_confirm_sheet.dart';

final _imageBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNk+M9Q'
  'DwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  String? result;
  var completed = false;

  Future<void> open(WidgetTester tester, {String initialCaption = ''}) async {
    result = null;
    completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await PhotoConfirmSheet.show(
                  context,
                  bytes: _imageBytes,
                  mimeType: 'image/jpeg',
                  fileName: 'zaid.jpg',
                  initialCaption: initialCaption,
                );
                completed = true;
              },
              child: const Text('Select image'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Select image'));
    await tester.pumpAndSettle();
  }

  testWidgets('waits for explicit confirmation', (tester) async {
    await open(tester);

    expect(completed, isFalse);
  });

  testWidgets('shows the file name and where it came from', (tester) async {
    await open(tester);

    expect(find.text('zaid.jpg'), findsOneWidget);
    expect(find.text('Photo library \u00b7 JPEG'), findsOneWidget);
  });

  testWidgets('prefills the caption with the draft', (tester) async {
    await open(tester, initialCaption: 'My draft');

    expect(find.text('My draft'), findsOneWidget);
  });

  testWidgets('Send photo returns the trimmed caption', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), '  one\ntwo  ');

    await tester.tap(find.text('Send photo'));
    await tester.pumpAndSettle();

    expect(result, 'one\ntwo');
  });

  testWidgets('Send photo allows no caption', (tester) async {
    await open(tester);

    await tester.tap(find.text('Send photo'));
    await tester.pumpAndSettle();

    expect(result, '');
  });

  testWidgets('Close discards the photo', (tester) async {
    await open(tester);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect([completed, result], [true, null]);
  });

  testWidgets('Back discards the photo', (tester) async {
    await open(tester);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect([completed, result], [true, null]);
  });

  testWidgets('tapping the photo row enlarges it', (tester) async {
    await open(tester);

    await tester.tap(find.text('zaid.jpg'));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
  });
}
