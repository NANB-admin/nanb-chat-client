import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/settings/widgets/tor_switch_dialog.dart';

void main() {
  late List<bool> answers;

  setUp(() => answers = []);

  Future<void> open(WidgetTester tester, {required bool enabling}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers
                .add(await confirmTorSwitch(context, enabling: enabling)),
            child: const Text('switch'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('switch'));
    await tester.pumpAndSettle();
  }

  Future<void> tapAndClose(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('turning on says it is more private', (tester) async {
    await open(tester, enabling: true);

    expect(find.textContaining('more private and secure'), findsOneWidget);
  });

  testWidgets('turning on says the connection is slower', (tester) async {
    await open(tester, enabling: true);

    expect(find.textContaining('a little slower'), findsOneWidget);
  });

  testWidgets('turning on says calls will be dropped', (tester) async {
    await open(tester, enabling: true);

    expect(find.textContaining('call will be dropped'), findsOneWidget);
  });

  testWidgets('turning on says calls are not routed through Tor',
      (tester) async {
    await open(tester, enabling: true);

    expect(find.textContaining('Calls are not routed through Tor'),
        findsOneWidget);
  });

  testWidgets('turning off says the IP address can be seen', (tester) async {
    await open(tester, enabling: false);

    expect(find.textContaining('IP address can be seen'), findsOneWidget);
  });

  testWidgets('turning off says calls will be dropped', (tester) async {
    await open(tester, enabling: false);

    expect(find.textContaining('call will be dropped'), findsOneWidget);
  });

  testWidgets('turning off says nothing about speed', (tester) async {
    await open(tester, enabling: false);

    expect(find.textContaining('slower'), findsNothing);
  });

  testWidgets('confirming turn on answers yes', (tester) async {
    await open(tester, enabling: true);

    await tapAndClose(tester, 'Turn on');

    expect(answers, [true]);
  });

  testWidgets('confirming turn off answers yes', (tester) async {
    await open(tester, enabling: false);

    await tapAndClose(tester, 'Turn off');

    expect(answers, [true]);
  });

  testWidgets('cancel answers no', (tester) async {
    await open(tester, enabling: true);

    await tapAndClose(tester, 'Cancel');

    expect(answers, [false]);
  });

  testWidgets('tapping outside answers no', (tester) async {
    await open(tester, enabling: true);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(answers, [false]);
  });
}
