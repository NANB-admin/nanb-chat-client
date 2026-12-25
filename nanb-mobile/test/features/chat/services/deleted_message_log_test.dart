import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/services/deleted_message_log.dart';

ChatMessage _message(String envelopeId, {String? cid, String? outboxId}) =>
    ChatMessage(
      envelopeId: envelopeId,
      conversationId: 'c1',
      senderDeviceId: 'bob-dev',
      clientMsgId: cid,
      outboxId: outboxId,
      body: 'hi',
      serverTs: DateTime.utc(2026),
      mine: false,
    );

class _CountingStorage extends SecureStorageInMemory {
  int writes = 0;

  @override
  Future<void> putString(String key, String value) {
    writes++;
    return super.putString(key, value);
  }
}

void main() {
  late SecureStorageInMemory storage;
  late DeletedMessageLog log;

  setUp(() {
    storage = SecureStorageInMemory();
    log = DeletedMessageLog(storage);
  });

  Future<bool> deleted({
    String envelopeId = 'fresh-envelope',
    String senderDeviceId = 'bob-dev',
    String? cid,
  }) =>
      log.contains(
          envelopeId: envelopeId,
          senderDeviceId: senderDeviceId,
          clientMsgId: cid);

  test('a remembered sender message id is recognised on a new envelope',
      () async {
    await log.remember([_message('e1', cid: 'cid-1')]);

    expect(await deleted(cid: 'cid-1'), isTrue);
  });

  test('a remembered envelope id is recognised', () async {
    await log.remember([_message('e1')]);

    expect(await deleted(envelopeId: 'e1'), isTrue);
  });

  test('the same message id from another sender is not recognised', () async {
    await log.remember([_message('e1', cid: 'cid-1')]);

    expect(await deleted(senderDeviceId: 'eve-dev', cid: 'cid-1'), isFalse);
  });

  test('an unacked send is remembered by its outbox id', () async {
    await log.remember([_message('outbox-1', outboxId: 'outbox-1')]);

    expect(await deleted(cid: 'outbox-1'), isTrue);
  });

  test('memory survives a restart', () async {
    await log.remember([_message('e1', cid: 'cid-1')]);

    log = DeletedMessageLog(storage);

    expect(await deleted(cid: 'cid-1'), isTrue);
  });

  test('the oldest entries are dropped beyond the capacity', () async {
    log = DeletedMessageLog(storage, capacity: 2);
    await log.remember([_message('e1')]);
    await log.remember([_message('e2'), _message('e3')]);

    expect(await deleted(envelopeId: 'e1'), isFalse);
  });

  test('the newest message survives a full batch', () async {
    log = DeletedMessageLog(storage, capacity: 2);
    await log.remember([_message('e1'), _message('e2'), _message('e3')]);

    expect(await deleted(envelopeId: 'e3'), isTrue);
  });

  test('remembering a known message again writes nothing', () async {
    final counting = _CountingStorage();
    log = DeletedMessageLog(counting);
    await log.remember([_message('e1', cid: 'cid-1')]);

    await log.remember([_message('e1', cid: 'cid-1')]);

    expect(counting.writes, 1);
  });

  test('clearing forgets everything', () async {
    await log.remember([_message('e1')]);

    await log.clear();

    expect(await deleted(envelopeId: 'e1'), isFalse);
  });
}
