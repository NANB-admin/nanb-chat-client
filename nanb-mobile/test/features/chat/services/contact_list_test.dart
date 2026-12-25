import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/services/contact_list.dart';

Conversation _convo(
  String id, {
  String? account,
  bool pending = false,
  bool blocked = false,
  ConversationKind kind = ConversationKind.oneToOne,
}) =>
    Conversation(
      id: id,
      peerUsername: '@$id',
      peerAccountId: account ?? 'acc-$id',
      peerDeviceId: 'dev-$id',
      peerIdentityPubKey: const [1],
      messages: const [],
      unreadCount: 0,
      pending: pending,
      blocked: blocked,
      kind: kind,
    );

List<String> _ids(List<Conversation> all) =>
    contactConversations(all, nameOf: (c) => c.peerUsername)
        .map((c) => c.id)
        .toList();

void main() {
  test('contacts are ordered by name', () {
    expect(_ids([_convo('zed'), _convo('amy')]), ['amy', 'zed']);
  });

  test('groups are not contacts', () {
    expect(_ids([_convo('g', kind: ConversationKind.group)]), isEmpty);
  });

  test('undecided message requests are not contacts', () {
    expect(_ids([_convo('a', pending: true)]), isEmpty);
  });

  test('blocked peers are not contacts', () {
    expect(_ids([_convo('a', blocked: true)]), isEmpty);
  });

  test('a peer with two chats is listed once', () {
    final all = [_convo('a', account: 'x'), _convo('b', account: 'x')];
    expect(_ids(all), hasLength(1));
  });
}
