import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/services/delivered_receipt_batcher.dart';
import 'package:nanb_chat/features/chat/services/delivered_receipt_reconfirmer.dart';
import 'package:nanb_chat/features/chat/services/delivered_receipt_watermark_store.dart';

ChatMessage _msg(String id, int ms,
        {bool mine = false, MessageKind kind = MessageKind.text}) =>
    ChatMessage(
      envelopeId: id,
      conversationId: 'c1',
      senderDeviceId: mine ? 'me' : 'peer',
      body: 'hi',
      serverTs: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
      mine: mine,
      kind: kind,
    );

Conversation _chat(List<ChatMessage> messages,
        {ConversationKind kind = ConversationKind.oneToOne,
        bool blocked = false}) =>
    Conversation(
      id: 'c1',
      peerUsername: 'peer',
      peerAccountId: 'p',
      peerDeviceId: 'pd',
      peerIdentityPubKey: const [],
      messages: messages,
      unreadCount: 0,
      kind: kind,
      blocked: blocked,
    );

void main() {
  late List<List<String>> sent;
  late DeliveredReceiptWatermarkStore watermarks;
  late DeliveredReceiptBatcher batcher;
  late DeliveredReceiptReconfirmer reconfirmer;

  setUp(() {
    sent = [];
    watermarks = DeliveredReceiptWatermarkStore(SecureStorageInMemory());
    batcher = DeliveredReceiptBatcher(
      watermarks: watermarks,
      send: (_, ids) async => sent.add(ids),
    );
    reconfirmer = DeliveredReceiptReconfirmer(
      batcher: batcher,
      watermarks: watermarks,
      perConversationLimit: 2,
    );
  });

  tearDown(() => batcher.dispose());

  Future<List<String>> reconfirm(Conversation c) async {
    await reconfirmer.reconfirm([c]);
    await pumpEventQueue();
    return [for (final ids in sent) ...ids];
  }

  test('with nothing confirmed yet, recent inbound messages are re-confirmed',
      () async {
    final ids = await reconfirm(_chat([_msg('a', 10), _msg('b', 20)]));

    expect(ids, ['a', 'b']);
  });

  test('only messages above the confirmed watermark are re-confirmed',
      () async {
    await watermarks.advance('c1', 10);

    final ids = await reconfirm(_chat([_msg('a', 10), _msg('b', 20)]));

    expect(ids, ['b']);
  });

  test('a chat confirmed up to its newest message sends nothing', () async {
    await watermarks.advance('c1', 20);

    final ids = await reconfirm(_chat([_msg('a', 10), _msg('b', 20)]));

    expect(ids, isEmpty);
  });

  test('our own and system messages are never re-confirmed', () async {
    final ids = await reconfirm(_chat([
      _msg('mine', 10, mine: true),
      _msg('sys', 20, kind: MessageKind.system),
    ]));

    expect(ids, isEmpty);
  });

  test('a group gets no delivered receipts', () async {
    final ids = await reconfirm(
        _chat([_msg('a', 10)], kind: ConversationKind.group));

    expect(ids, isEmpty);
  });

  test('a blocked contact gets no delivered receipts', () async {
    final ids = await reconfirm(_chat([_msg('a', 10)], blocked: true));

    expect(ids, isEmpty);
  });

  test('only the most recent inbound messages are considered', () async {
    final ids = await reconfirm(
        _chat([_msg('a', 10), _msg('b', 20), _msg('c', 30)]));

    expect(ids, ['b', 'c']);
  });

  test('a re-confirmed message moves the watermark once sent', () async {
    await reconfirm(_chat([_msg('a', 10), _msg('b', 20)]));

    expect(await watermarks.watermarkOf('c1'), 20);
  });
}
