import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/processed_envelope_log.dart';

void main() {
  late SecureStorageInMemory storage;

  setUp(() => storage = SecureStorageInMemory());

  test('an id is not persisted before the database is', () async {
    final barrier = Completer<void>();
    final log =
        ProcessedEnvelopeLog(storage: storage, durable: () => barrier.future);

    await log.add('env-1');
    await pumpEventQueue();

    expect(await storage.getString(ProcessedEnvelopeLog.storageKey), isNull);
  });

  test('an id is not persisted when the database write failed', () async {
    final log = ProcessedEnvelopeLog(
        storage: storage, durable: () async => throw StateError('quota'));

    await log.add('env-1');
    await pumpEventQueue();

    expect(await storage.getString(ProcessedEnvelopeLog.storageKey), isNull);
  });
}
