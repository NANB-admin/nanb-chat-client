import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/chat_list_filter.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/services/chat_list_view.dart';

Conversation _convo(
  String id, {
  int unread = 0,
  bool pinned = false,
  bool archived = false,
  bool blocked = false,
  ConversationKind kind = ConversationKind.oneToOne,
}) =>
    Conversation(
      id: id,
      peerUsername: '@$id',
      peerAccountId: 'acc-$id',
      peerDeviceId: 'dev-$id',
      peerIdentityPubKey: const [1],
      messages: const [],
      unreadCount: unread,
      pinned: pinned,
      archived: archived,
      blocked: blocked,
      kind: kind,
    );

List<String> _ids(
  List<Conversation> all, {
  ChatListFilter filter = ChatListFilter.all,
  bool archived = false,
}) =>
    visibleConversations(all, archived: archived, filter: filter, query: '')
        .map((c) => c.id)
        .toList();

void main() {
  test('the unread filter keeps only chats with unread messages', () {
    final all = [_convo('a'), _convo('b', unread: 2)];
    expect(_ids(all, filter: ChatListFilter.unread), ['b']);
  });

  test('the groups filter keeps only groups', () {
    final all = [_convo('a'), _convo('g', kind: ConversationKind.group)];
    expect(_ids(all, filter: ChatListFilter.groups), ['g']);
  });

  test('pinned chats come first', () {
    expect(_ids([_convo('a'), _convo('b', pinned: true)]), ['b', 'a']);
  });

  test('blocked chats are never listed', () {
    expect(_ids([_convo('a', blocked: true)]), isEmpty);
  });

  test('the archived shelf lists only archived chats', () {
    final all = [_convo('a'), _convo('b', archived: true)];
    expect(_ids(all, archived: true), ['b']);
  });
}
