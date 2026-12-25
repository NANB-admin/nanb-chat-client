import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/interrupted_decrypt_log.dart';

void main() {
  late SecureStorageInMemory storage;

  setUp(() => storage = SecureStorageInMemory());

  InterruptedDecryptLog run({bool diskFails = false}) => InterruptedDecryptLog(
        storage: storage,
        durable: () async {
          if (diskFails) throw StateError('quota');
        },
      );

  test('a decrypt never settled is reported to the next run', () async {
    await run().begin('env-1');

    expect(await run().wasInterrupted('env-1'), isTrue);
  });

  test('a settled decrypt is not', () async {
    final first = run();
    await first.begin('env-1');
    await first.settle('env-1');

    expect(await run().wasInterrupted('env-1'), isFalse);
  });

  test('one whose save failed still is', () async {
    final first = run(diskFails: true);
    await first.begin('env-1');
    await first.settle('env-1');

    expect(await run().wasInterrupted('env-1'), isTrue);
  });

  test('a repeat within the same run is not', () async {
    final log = run();
    await log.begin('env-1');

    expect(await log.wasInterrupted('env-1'), isFalse);
  });
}
