import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/services/notifier_service_host.dart';
import 'package:nanb_chat/features/chat/services/typing_service.dart';

const _convoId = '1to1:a:b';

class _FakeHost implements NotifierServiceHost {
  _FakeHost(this.convo);

  Conversation? convo;
  final sent = <Map<String, Object>>[];

  @override
  Conversation? conversation(String id) => convo;

  @override
  void sendEphemeral(Map<String, Object?> frame) {
    sent.add({for (final e in frame.entries) e.key: e.value ?? ''});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

Conversation _oneToOne() => const Conversation(
      id: _convoId,
      peerUsername: 'bob',
      peerAccountId: 'acc-b',
      peerDeviceId: 'dev-b',
      peerIdentityPubKey: [],
      messages: [],
      unreadCount: 0,
      kind: ConversationKind.oneToOne,
    );

void main() {
  test('sends a typing frame to the peer device when enabled', () {
    final host = _FakeHost(_oneToOne());
    TypingService(host, sendEnabled: () => true).sendTyping(_convoId, true);
    expect(host.sent, hasLength(1));
    expect(host.sent.single['recipient_device_id'], 'dev-b');
  });

  test('sends nothing when typing indicators are turned off', () {
    final host = _FakeHost(_oneToOne());
    TypingService(host, sendEnabled: () => false).sendTyping(_convoId, true);
    expect(host.sent, isEmpty);
  });

  test('also suppresses the "stopped typing" frame when turned off', () {
    final host = _FakeHost(_oneToOne());
    TypingService(host, sendEnabled: () => false).sendTyping(_convoId, false);
    expect(host.sent, isEmpty);
  });

  test('reads the setting at send time, so a toggle applies immediately', () {
    final host = _FakeHost(_oneToOne());
    var enabled = true;
    final service = TypingService(host, sendEnabled: () => enabled);
    service.sendTyping(_convoId, true);
    enabled = false;
    service.sendTyping(_convoId, true);
    expect(host.sent, hasLength(1));
  });

  test('defaults to sending when no setting is wired', () {
    final host = _FakeHost(_oneToOne());
    TypingService(host).sendTyping(_convoId, true);
    expect(host.sent, hasLength(1));
  });
}
