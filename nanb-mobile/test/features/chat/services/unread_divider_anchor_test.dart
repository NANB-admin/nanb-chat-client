import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/services/unread_divider_anchor.dart';

ChatMessage _msg(String id, {bool mine = false}) => ChatMessage(
      envelopeId: id,
      conversationId: 'c',
      senderDeviceId: mine ? 'me' : 'bob',
      body: id,
      serverTs: DateTime.utc(2026),
      mine: mine,
    );

Conversation _conv(int unread, List<ChatMessage> messages) => Conversation(
      id: 'c',
      peerUsername: 'bob',
      peerAccountId: 'b',
      peerDeviceId: 'bob',
      peerIdentityPubKey: const [],
      peerX25519PubKey: const [],
      messages: messages,
      unreadCount: unread,
    );

void main() {
  test('points at the first of the unread incoming messages', () {
    final anchor = UnreadDividerAnchor();

    expect(anchor.resolve(_conv(2, [_msg('a'), _msg('b'), _msg('c')])), 'b');
  });

  test('does not count my own messages as unread', () {
    final anchor = UnreadDividerAnchor();

    expect(
      anchor.resolve(_conv(1, [_msg('a'), _msg('b'), _msg('m', mine: true)])),
      'b',
    );
  });

  test('has no anchor when nothing was unread on opening', () {
    final anchor = UnreadDividerAnchor();

    expect(anchor.resolve(_conv(0, [_msg('a')])), isNull);
  });

  test('stays put after the chat is read and more messages arrive', () {
    final anchor = UnreadDividerAnchor()
      ..resolve(_conv(1, [_msg('a'), _msg('b')]));

    expect(anchor.resolve(_conv(0, [_msg('a'), _msg('b'), _msg('c')])), 'b');
  });

  test('gains no anchor from messages arriving while the chat is open', () {
    final anchor = UnreadDividerAnchor()..resolve(_conv(0, [_msg('a')]));

    expect(anchor.resolve(_conv(1, [_msg('a'), _msg('b')])), isNull);
  });

  test('waits for the messages to load', () {
    final anchor = UnreadDividerAnchor()..resolve(_conv(1, const []));

    expect(anchor.resolve(_conv(0, [_msg('a')])), 'a');
  });
}
