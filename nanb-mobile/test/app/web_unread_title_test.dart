import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/web_unread_title.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';

Conversation _convo(String id,
    {int unread = 0, bool muted = false, bool blocked = false}) {
  return Conversation(
    id: id,
    peerUsername: id,
    peerAccountId: '$id-acc',
    peerDeviceId: '$id-dev',
    peerIdentityPubKey: const [1, 2, 3],
    messages: const [],
    unreadCount: unread,
    muted: muted,
    blocked: blocked,
  );
}

void main() {
  group('unreadTitle', () {
    test('is plain when nothing is unread', () {
      expect(unreadTitle(0), 'Chat');
    });

    test('shows the count', () {
      expect(unreadTitle(3), '(3) Chat');
    });

    test('caps the count at 99+', () {
      expect(unreadTitle(250), '(99+) Chat');
    });
  });

  group('totalUnread', () {
    test('sums unread across chats', () {
      expect(totalUnread([_convo('a', unread: 2), _convo('b', unread: 3)]), 5);
    });

    test('ignores muted chats', () {
      expect(totalUnread([_convo('a', unread: 2, muted: true)]), 0);
    });

    test('ignores blocked chats', () {
      expect(totalUnread([_convo('a', unread: 2, blocked: true)]), 0);
    });
  });
}
