import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/design_tokens.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/group_member.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/widgets/reply_preview.dart';
import 'package:nanb_chat/features/chat/widgets/thread_messages_list.dart';

// Media bubbles ask the notifier for their bytes; none are needed to check the
// quote chip, so report "nothing cached / nothing to load".
class _MediaStubNotifier extends ChangeNotifier
    implements ConversationsNotifier {
  @override
  Conversation? byId(String id) => null;

  @override
  String get myAccountId => '';

  @override
  List<int>? cachedMediaBytes(ChatMessage m) => null;

  @override
  Future<List<int>?> mediaBytesFor(ChatMessage m) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

ChatMessage _media({
  required String filename,
  String? replyWho,
  String? replyText,
}) =>
    ChatMessage(
      envelopeId: 'env-$filename',
      conversationId: '1to1:me:bob',
      senderDeviceId: 'dev-me',
      body: '',
      serverTs: DateTime(2026, 1, 1, 10),
      mine: true,
      kind: MessageKind.image,
      mediaId: 'm1',
      mediaMime: 'image/png',
      mediaFilename: filename,
      replyToEnvelopeId: replyWho == null ? null : 'env-target',
      replyToSender: replyWho,
      replyToPreview: replyText,
    );

Widget _host(ChatMessage m) => MaterialApp(
      theme: buildLightTheme(),
      home: Scaffold(
        body: MessagesList(
          messages: [m],
          hasMoreOlderMessages: false,
          scrollController: ScrollController(),
          t: DesignTokens.light,
          notifier: _MediaStubNotifier(),
          isGroup: false,
          members: const <GroupMember>[],
          onReply: (_) {},
          messageKeys: <String, GlobalKey>{},
        ),
      ),
    );

void main() {
  testWidgets('a sticker sent as a reply shows the quoted message',
      (tester) async {
    await tester.pumpWidget(_host(
        _media(filename: 'sticker.png', replyWho: 'bob', replyText: 'hello')));
    expect(find.byType(ReplyPreview), findsOneWidget);
    expect(find.text('hello'), findsOneWidget);
  });

  testWidgets('an image sent as a reply shows the quoted message',
      (tester) async {
    await tester.pumpWidget(_host(
        _media(filename: 'photo.png', replyWho: 'bob', replyText: 'hello')));
    expect(find.byType(ReplyPreview), findsOneWidget);
  });

  testWidgets('a sticker that is not a reply shows no quote', (tester) async {
    await tester.pumpWidget(_host(_media(filename: 'sticker.png')));
    expect(find.byType(ReplyPreview), findsNothing);
  });
}
