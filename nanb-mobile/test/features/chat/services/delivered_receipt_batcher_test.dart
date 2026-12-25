import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/models/pending_delivered_receipt.dart';
import 'package:nanb_chat/features/chat/services/delivered_receipt_batcher.dart';
import 'package:nanb_chat/features/chat/services/delivered_receipt_watermark_store.dart';

/// One send the batcher made: which chat, and the ids the receipt named.
class _SentReceipt {
  _SentReceipt(this.conversationId, this.ids);
  final String conversationId;
  final List<String> ids;
}

PendingDeliveredReceipt _receipt(String id, int ms, {String? cid}) =>
    PendingDeliveredReceipt(
      envelopeId: id,
      clientMsgId: cid,
      serverTs: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    );

void main() {
  const window = Duration(milliseconds: 20);
  late List<_SentReceipt> sent;
  late DeliveredReceiptWatermarkStore watermarks;
  late DeliveredReceiptBatcher batcher;

  /// When set, the next send waits on it — a receipt still in flight.
  Completer<void>? gate;

  /// When true, sends fail.
  late bool failing;

  setUp(() {
    sent = [];
    gate = null;
    failing = false;
    watermarks = DeliveredReceiptWatermarkStore(SecureStorageInMemory());
    batcher = DeliveredReceiptBatcher(
      watermarks: watermarks,
      window: window,
      maxMessagesPerReceipt: 3,
      send: (conversationId, ids) async {
        sent.add(_SentReceipt(conversationId, ids));
        final g = gate;
        if (g != null) await g.future;
        if (failing) throw StateError('offline');
      },
    );
  });

  tearDown(() => batcher.dispose());

  Future<void> afterWindow() async {
    await Future<void>.delayed(window * 2);
    await pumpEventQueue();
  }

  test('a lone receipt goes out at once', () async {
    batcher.add('c1', [_receipt('a', 1)]);
    await pumpEventQueue();

    expect(sent.single.ids, ['a']);
  });

  test('a receipt names the client message id as well', () async {
    batcher.add('c1', [_receipt('a', 1, cid: 'cid-a')]);
    await pumpEventQueue();

    expect(sent.single.ids, ['a', 'cid-a']);
  });

  test('receipts arriving while one is in flight wait for it', () async {
    gate = Completer<void>();
    batcher.add('c1', [_receipt('a', 1)]);
    await pumpEventQueue();

    batcher.add('c1', [_receipt('b', 2)]);
    batcher.add('c1', [_receipt('c', 3)]);
    await pumpEventQueue();

    expect(sent, hasLength(1));
  });

  test('receipts held behind an in-flight one leave together in one receipt',
      () async {
    gate = Completer<void>();
    batcher.add('c1', [_receipt('a', 1)]);
    await pumpEventQueue();
    batcher.add('c1', [_receipt('b', 2)]);
    batcher.add('c1', [_receipt('c', 3)]);

    gate!.complete();
    gate = null;
    await afterWindow();

    expect(sent.last.ids, ['b', 'c']);
  });

  test('another chat is not held up by one chat in flight', () async {
    gate = Completer<void>();
    batcher.add('c1', [_receipt('a', 1)]);
    await pumpEventQueue();

    batcher.add('c2', [_receipt('b', 2)]);
    await pumpEventQueue();

    expect(sent.map((s) => s.conversationId), ['c1', 'c2']);
  });

  test('nothing is sent while held', () async {
    batcher.hold();
    batcher.add('c1', [_receipt('a', 1)]);
    batcher.add('c1', [_receipt('b', 2)]);
    await afterWindow();

    expect(sent, isEmpty);
  });

  test('release sends one receipt per conversation', () async {
    batcher.hold();
    batcher.add('c1', [_receipt('a', 1)]);
    batcher.add('c2', [_receipt('b', 2)]);
    batcher.add('c1', [_receipt('c', 3)]);

    batcher.release();
    await pumpEventQueue();

    expect(
        {for (final s in sent) s.conversationId: s.ids},
        {
          'c1': ['a', 'c'],
          'c2': ['b'],
        });
  });

  test('a nested hold keeps receipts until the outer release', () async {
    batcher.hold();
    batcher.hold();
    batcher.add('c1', [_receipt('a', 1)]);

    batcher.release();
    await pumpEventQueue();

    expect(sent, isEmpty);
  });

  test('a message already queued is not named twice', () async {
    batcher.hold();
    batcher.add('c1', [_receipt('a', 1)]);
    batcher.add('c1', [_receipt('a', 1)]);

    batcher.release();
    await pumpEventQueue();

    expect(sent.single.ids, ['a']);
  });

  test('a backlog larger than one receipt leaves in several', () async {
    batcher.hold();
    batcher.add('c1', [for (var i = 0; i < 5; i++) _receipt('m$i', i)]);

    batcher.release();
    await afterWindow();

    expect(sent.map((s) => s.ids), [
      ['m0', 'm1', 'm2'],
      ['m3', 'm4'],
    ]);
  });

  test('a failed receipt is not retried on its own', () async {
    failing = true;
    batcher.add('c1', [_receipt('a', 1)]);
    await afterWindow();
    await afterWindow();

    expect(sent, hasLength(1));
  });

  test('a successful receipt moves the seeded chat\'s watermark to it',
      () async {
    batcher.seed('c1', const []);
    batcher.add('c1', [_receipt('a', 10), _receipt('b', 20)]);
    await pumpEventQueue();

    expect(await watermarks.watermarkOf('c1'), 20);
  });

  test('a success before the chat is seeded leaves the watermark alone',
      () async {
    batcher.add('c1', [_receipt('a', 10)]);
    await pumpEventQueue();

    expect(await watermarks.watermarkOf('c1'), isNull);
  });

  test('the watermark stops below a message whose receipt failed', () async {
    batcher.seed('c1', const []);
    failing = true;
    batcher.add('c1', [_receipt('a', 10)]);
    await afterWindow();

    failing = false;
    batcher.add('c1', [_receipt('b', 20)]);
    await afterWindow();

    expect(await watermarks.watermarkOf('c1'), 9);
  });

  test('seeding a failed message again sends it again', () async {
    failing = true;
    batcher.add('c1', [_receipt('a', 10)]);
    await afterWindow();
    failing = false;

    batcher.seed('c1', [_receipt('a', 10)]);
    await afterWindow();

    expect(sent.map((s) => s.ids), [
      ['a'],
      ['a'],
    ]);
  });

  test('a failure left out of a later seed no longer pins the watermark',
      () async {
    failing = true;
    batcher.add('c1', [_receipt('old', 10)]);
    await afterWindow();
    failing = false;

    batcher.seed('c1', [_receipt('new', 20)]);
    await afterWindow();

    expect(await watermarks.watermarkOf('c1'), 20);
  });

  test('clear forgets the watermarks', () async {
    batcher.seed('c1', const []);
    batcher.add('c1', [_receipt('a', 10)]);
    await pumpEventQueue();

    await batcher.clear();

    expect(await watermarks.watermarkOf('c1'), isNull);
  });

  test('clear drops receipts still held', () async {
    batcher.hold();
    batcher.add('c1', [_receipt('a', 1)]);

    await batcher.clear();
    batcher.release();
    await pumpEventQueue();

    expect(sent, isEmpty);
  });
}
