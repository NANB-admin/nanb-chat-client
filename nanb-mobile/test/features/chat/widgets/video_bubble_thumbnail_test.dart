import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/widgets/thread_media_bubbles.dart';

class _Notifier extends Mock implements ConversationsNotifier {}

void main() {
  ChatMessage message({String? mediaId}) => ChatMessage(
        envelopeId: 'env-1',
        conversationId: 'c1',
        senderDeviceId: 'd1',
        body: '',
        serverTs: DateTime.utc(2026),
        mine: true,
        kind: MessageKind.video,
        mediaId: mediaId,
      );

  testWidgets('asks for the preview again once the upload finishes',
      (tester) async {
    final notifier = _Notifier();
    registerFallbackValue(message());
    when(() => notifier.videoThumbnailFor(any()))
        .thenAnswer((_) async => null);
    Future<void> show(ChatMessage m) => tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: VideoBubbleAsync(message: m, notifier: notifier))));
    await show(message());

    await show(message(mediaId: 'm-1'));

    verify(() => notifier.videoThumbnailFor(any())).called(2);
  });
}
