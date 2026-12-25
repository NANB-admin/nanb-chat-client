import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/widgets/app_sheet.dart';

Future<void> openSheet(WidgetTester tester, {VoidCallback? onBack}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () => showAppSheet<void>(
          context,
          builder: (_) => AppSheet(
            title: 'Share',
            onBack: onBack,
            child: const Text('body'),
          ),
        ),
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows its title', (tester) async {
    await openSheet(tester);
    expect(find.text('Share'), findsOneWidget);
  });

  testWidgets('shows its content', (tester) async {
    await openSheet(tester);
    expect(find.text('body'), findsOneWidget);
  });

  testWidgets('close button dismisses the sheet', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('body'), findsNothing);
  });

  testWidgets('has no back button by default', (tester) async {
    await openSheet(tester);
    expect(find.byTooltip('Back'), findsNothing);
  });

  testWidgets('back button calls onBack', (tester) async {
    var calls = 0;
    await openSheet(tester, onBack: () => calls++);
    await tester.tap(find.byTooltip('Back'));
    expect(calls, 1);
  });
}
