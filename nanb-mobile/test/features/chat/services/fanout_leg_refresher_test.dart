import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/crypto/crypto_bridge.dart';
import 'package:nanb_chat/core/db/app_database.dart';
import 'package:nanb_chat/core/models/envelope.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/pending_fanout_leg.dart';
import 'package:nanb_chat/features/chat/services/fanout_leg_refresher.dart';
import 'package:nanb_chat/features/chat/services/notifier_service_host.dart';

class _Host extends Fake implements NotifierServiceHost {
  Conversation? chat;

  @override
  final AppDatabaseInMemory db = AppDatabaseInMemory();

  @override
  Conversation? conversation(String id) => chat;

  @override
  Future<T> runLocked<T>(String id, Future<T> Function() body) => body();
}

class _Crypto extends Fake implements CryptoBridge {
  @override
  Future<List<int>> encrypt({
    required String groupId,
    required List<int> plaintext,
  }) async =>
      plaintext;
}

final _sentAt = DateTime.utc(2026, 1, 1, 12);

ChatMessage _message({DateTime? expiresAt}) => ChatMessage(
      envelopeId: 'env-1',
      conversationId: 'c',
      senderDeviceId: 'me',
      body: 'edited text',
      serverTs: _sentAt,
      mine: true,
      clientMsgId: 'cid-1',
      expiresAt: expiresAt,
    );

Conversation _chat(List<ChatMessage> messages) => Conversation(
      id: 'c',
      peerUsername: 'bob',
      peerAccountId: 'acc-b',
      peerDeviceId: 'bob-dev',
      peerIdentityPubKey: const [],
      messages: messages,
      unreadCount: 0,
    );

PendingFanoutLeg _leg({
  String? clientMsgId = 'cid-1',
  int? ttlSeconds,
  String type = EnvelopeType.mlsApplication,
}) =>
    PendingFanoutLeg(
      id: 'leg',
      createdAtMs: _sentAt.millisecondsSinceEpoch,
      clientMsgId: clientMsgId,
      envelopeId: 'env-1',
      payload: SubmitMessagePayload(
        conversationId: 'c',
        envelopeType: type,
        recipientAccountId: 'acc-b',
        recipientDeviceId: 'web',
        ciphertext: const [1],
        ttlSeconds: ttlSeconds,
      ),
    );

void main() {
  late _Host host;
  late FanoutLegRefresher refresher;

  setUp(() {
    host = _Host()..chat = _chat([_message()]);
    refresher = FanoutLegRefresher(
      host: host,
      crypto: _Crypto(),
      clock: () => _sentAt.add(const Duration(seconds: 40)),
    );
  });

  test('an MLS copy is re-encrypted from the stored message', () async {
    final payload = await refresher.refresh(_leg());

    expect(utf8.decode(payload!.ciphertext), endsWith('edited text'));
  });

  test('a message no longer loaded is read from the database', () async {
    host.chat = _chat(const []);
    await host.db.upsertMessages('c', [_message()]);

    expect(await refresher.refresh(_leg()), isNotNull);
  });

  test('a deleted message is not sent', () async {
    host.chat = _chat(const []);

    expect(await refresher.refresh(_leg()), isNull);
  });

  test('a deleted chat is not sent to', () async {
    host.chat = null;

    expect(await refresher.refresh(_leg()), isNull);
  });

  test('the timer of a disappearing message keeps running', () async {
    host.chat = _chat(
        [_message(expiresAt: _sentAt.add(const Duration(seconds: 100)))]);

    final payload = await refresher.refresh(_leg(ttlSeconds: 100));

    expect(payload!.ttlSeconds, 60);
  });

  test('an expired message is not sent', () async {
    host.chat = _chat(
        [_message(expiresAt: _sentAt.add(const Duration(seconds: 30)))]);

    expect(await refresher.refresh(_leg(ttlSeconds: 30)), isNull);
  });

  test('a replayed copy loses the time it waited from its TTL', () async {
    final payload = await refresher
        .refresh(_leg(clientMsgId: null, ttlSeconds: 100));

    expect(payload!.ttlSeconds, 60);
  });

  test('a replayed copy past its TTL is not sent', () async {
    expect(await refresher.refresh(_leg(clientMsgId: null, ttlSeconds: 30)),
        isNull);
  });
}
