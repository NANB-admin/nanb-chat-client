import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/features/chat/widgets/attach_sheet.dart';

void main() {
  AttachAction? result;

  Future<void> open(WidgetTester tester) async {
    result = null;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async => result = await AttachSheet.show(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<AttachAction?> choose(WidgetTester tester, List<String> labels) async {
    await open(tester);
    for (final label in labels) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    return result;
  }

  testWidgets('offers Photos, Camera, Documents and Stickers', (tester) async {
    await open(tester);

    for (final label in ['Gallery', 'Camera', 'Documents', 'Stickers']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('does not offer Location or Contact', (tester) async {
    await open(tester);

    expect(find.text('Location'), findsNothing);
    expect(find.text('Contact'), findsNothing);
  });

  testWidgets('Camera then Take photo returns takePhoto', (tester) async {
    expect(await choose(tester, ['Camera', 'Take photo']),
        AttachAction.takePhoto);
  });

  testWidgets('Camera then Record video returns recordVideo', (tester) async {
    expect(await choose(tester, ['Camera', 'Record video']),
        AttachAction.recordVideo);
  });

  testWidgets('Photos then Photo returns photo', (tester) async {
    expect(await choose(tester, ['Gallery', 'Photo']), AttachAction.photo);
  });

  testWidgets('Photos then Video returns video', (tester) async {
    expect(await choose(tester, ['Gallery', 'Video']), AttachAction.video);
  });

  testWidgets('Documents returns file', (tester) async {
    expect(await choose(tester, ['Documents']), AttachAction.file);
  });

  testWidgets('Stickers returns sticker', (tester) async {
    expect(await choose(tester, ['Stickers']), AttachAction.sticker);
  });

  testWidgets('Back returns from a sub-page to the Share grid', (tester) async {
    await open(tester);
    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Share'), findsOneWidget);
  });
}
