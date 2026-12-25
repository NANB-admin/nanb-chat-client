import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/models/system_event.dart';
import 'package:nanb_chat/features/chat/services/contact_book.dart';
import 'package:nanb_chat/features/chat/services/contact_record_store.dart';

const _peer = 'peer-acc';

Conversation _convo({
  bool pending = false,
  bool blocked = false,
  bool verified = false,
  List<int> key = const [1, 2, 3],
  List<ChatMessage> messages = const [],
}) =>
    Conversation(
      id: 'c1',
      peerUsername: 'bob',
      peerAccountId: _peer,
      peerDeviceId: 'bob-dev',
      peerIdentityPubKey: key,
      messages: messages,
      unreadCount: 0,
      pending: pending,
      blocked: blocked,
      verified: verified,
    );

ChatMessage _message({MessageKind kind = MessageKind.text}) => ChatMessage(
      envelopeId: 'e1',
      conversationId: 'c1',
      senderDeviceId: 'bob-dev',
      body: 'hi',
      serverTs: DateTime.utc(2026),
      mine: false,
      kind: kind,
    );

void main() {
  late SecureStorageInMemory storage;
  late ContactBook book;

  Future<ContactBook> open() async {
    final opened = ContactBook(ContactRecordStore(storage));
    await opened.load();
    return opened;
  }

  setUp(() async {
    storage = SecureStorageInMemory();
    book = await open();
  });

  Conversation recreated({List<int> key = const [1, 2, 3]}) =>
      book.restore(_convo(pending: true, key: key), _peer);

  test('an accepted peer is restored as not pending', () {
    book.observe([_convo()]);

    expect(recreated().pending, isFalse);
  });

  test('a never-accepted peer stays pending', () {
    book.observe([_convo(pending: true)]);

    expect(recreated().pending, isTrue);
  });

  test('a changed identity key stays pending', () {
    book.observe([_convo()]);

    expect(recreated(key: const [9, 9, 9]).pending, isTrue);
  });

  test('a changed identity key drops verification', () {
    book.observe([_convo(verified: true)]);

    final restored = book.restore(
        _convo(pending: true, verified: true, key: const [9]), _peer);

    expect(restored.verified, isFalse);
  });

  test('an unknown identity key stays pending', () {
    book.observe([_convo()]);

    expect(recreated(key: const []).pending, isTrue);
  });

  test('a pending changed-key request does not replace the pinned key', () {
    book.observe([_convo()]);

    book.observe([_convo(pending: true, key: const [9])]);

    expect(recreated().pending, isFalse);
  });

  test('verification is restored for the same key', () {
    book.observe([_convo(verified: true)]);

    expect(recreated().verified, isTrue);
  });

  test('a block is restored', () {
    book.observe([_convo(blocked: true)]);

    expect(recreated().blocked, isTrue);
  });

  test('an unblock is remembered', () {
    book.observe([_convo(blocked: true)]);

    book.observe([_convo()]);

    expect(recreated().blocked, isFalse);
  });

  test('a chat the user starts is not pending even if the key changed', () {
    book.observe([_convo()]);

    final restored =
        book.restore(_convo(key: const [9]), _peer, userInitiated: true);

    expect(restored.pending, isFalse);
  });

  test('records survive a restart', () async {
    book.observe([_convo()]);
    await book.flush();

    book = await open();

    expect(recreated().pending, isFalse);
  });

  test('a deleted chat with nothing visible is hidden', () {
    book.noteDeleted(_convo());

    expect(book.isHidden(_convo()), isTrue);
  });

  test('a deleted chat holding only a system line is hidden', () {
    book.noteDeleted(_convo());

    final revived = _convo(messages: [_message(kind: MessageKind.system)]);

    expect(book.isHidden(revived), isTrue);
  });

  test('a deleted chat with a new message is shown', () {
    book.noteDeleted(_convo());

    expect(book.isHidden(_convo(messages: [_message()])), isFalse);
  });

  test('a shown chat stays shown after its messages go', () {
    book.noteDeleted(_convo());
    book.observe([_convo(messages: [_message()])]);

    expect(book.isHidden(_convo()), isFalse);
  });

  test('a deleted chat the user reopens is shown', () {
    book.noteDeleted(_convo());

    book.noteReopened(_peer);

    expect(book.isHidden(_convo()), isFalse);
  });

  test('a blocked chat is never hidden, so it can be unblocked', () {
    book.noteDeleted(_convo(blocked: true));

    expect(book.isHidden(_convo(blocked: true)), isFalse);
  });

  test('the blocked id of a deleted chat is still listed', () {
    book.noteDeleted(_convo(blocked: true));

    expect(book.blockedConversationIds, ['c1']);
  });

  test('clearing forgets every record', () async {
    book.observe([_convo()]);

    await book.clear();

    expect(recreated().pending, isTrue);
  });

  test('a missed call brings a deleted chat back into view', () async {
    final contacts = await open();
    contacts.noteDeleted(_convo());
    final call = ChatMessage(
      envelopeId: 'local-call-1',
      conversationId: 'c1',
      senderDeviceId: 'system',
      body: SystemEvent.call(
        outgoing: false,
        outcome: 'missed',
        at: DateTime.utc(2026),
      ).toJsonString(),
      serverTs: DateTime.utc(2026),
      mine: false,
      kind: MessageKind.system,
    );

    expect(contacts.isHidden(_convo(messages: [call])), isFalse);
  });
}
