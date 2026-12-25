import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/widgets/thread_media_bubbles.dart';

/// Only the two calls the image bubble makes; every download fails.
class _FailingMedia implements ConversationsNotifier {
  int downloads = 0;

  @override
  List<int>? cachedMediaBytes(ChatMessage m) => null;

  @override
  Future<List<int>?> mediaBytesFor(ChatMessage m) async {
    downloads++;
    throw StateError('download failed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_FailingMedia> _pump(WidgetTester tester) async {
  final media = _FailingMedia();
  await tester.pumpWidget(MaterialApp(
    theme: buildLightTheme(),
    home: Material(
      child: ImageBubbleAsync(
        notifier: media,
        message: ChatMessage(
          envelopeId: 'e1',
          conversationId: 'c1',
          senderDeviceId: 'd1',
          body: '',
          serverTs: DateTime.utc(2026),
          mine: false,
          kind: MessageKind.image,
        ),
      ),
    ),
  ));
  await tester.pump();
  return media;
}

void main() {
  testWidgets('a failed download says so', (tester) async {
    await _pump(tester);

    expect(find.text("Couldn't load. Tap to retry"), findsOneWidget);
  });

  testWidgets('tapping a failed image downloads it again', (tester) async {
    final media = await _pump(tester);

    await tester.tap(find.text("Couldn't load. Tap to retry"));
    await tester.pump();

    expect(media.downloads, 2);
  });
}
