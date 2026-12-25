import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/design_tokens.dart';
import 'package:nanb_chat/features/chat/widgets/catchup_indicator.dart';

Widget _host(VoidCallback onTap) => MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
              ),
            ),
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: CatchupIndicator(t: DesignTokens.light),
            ),
          ],
        ),
      ),
    );

void main() {
  testWidgets('shows a thin progress bar', (tester) async {
    await tester.pumpWidget(_host(() {}));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets('shows the Updating caption', (tester) async {
    await tester.pumpWidget(_host(() {}));
    expect(find.text('Updating…'), findsOneWidget);
  });

  testWidgets('does not intercept taps on the list beneath', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_host(() => taps++));
    await tester.tap(find.text('Updating…'), warnIfMissed: false);
    expect(taps, 1);
  });
}
