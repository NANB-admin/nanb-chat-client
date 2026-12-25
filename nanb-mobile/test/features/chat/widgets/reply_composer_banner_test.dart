import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/design_tokens.dart';
import 'package:nanb_chat/features/chat/widgets/thread_bars.dart';

void main() {
  testWidgets('an edit banner is not worded as a reply', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: Builder(
          builder: (context) => ReplyComposerBanner(
            t: DesignTokens.of(context),
            title: 'Editing message',
            preview: 'hello',
            onCancel: () {},
          ),
        ),
      ),
    ));

    expect(find.text('Editing message'), findsOneWidget);
  });
}
