import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/processed_envelope_log.dart';

class CountingStorage extends SecureStorageInMemory {
  int writes = 0;

  @override
  Future<void> putString(String key, String value) {
    writes++;
    return super.putString(key, value);
  }
}

void main() {
  const delay = Duration(milliseconds: 40);

  group('ProcessedEnvelopeLog write delay', () {
    test('folds a burst of adds into one storage write', () async {
      final storage = CountingStorage();
      final log = ProcessedEnvelopeLog(storage: storage, writeDelay: delay);

      for (var i = 0; i < 20; i++) {
        await log.add('env-$i');
      }
      await Future<void>.delayed(delay * 3);

      expect(storage.writes, 1);
    });

    test('does not write before the delay elapses', () async {
      final storage = CountingStorage();
      final log = ProcessedEnvelopeLog(storage: storage, writeDelay: delay);

      await log.add('env-1');

      expect(storage.writes, 0);
    });

    test('still answers contains from memory before the write lands',
        () async {
      final log =
          ProcessedEnvelopeLog(storage: CountingStorage(), writeDelay: delay);

      await log.add('env-1');

      expect(await log.contains('env-1'), isTrue);
    });

    test('flush persists the pending change immediately', () async {
      final storage = CountingStorage();
      final log = ProcessedEnvelopeLog(storage: storage, writeDelay: delay);
      await log.add('env-1');

      await log.flush();

      expect(storage.writes, 1);
    });

    test('persists what was added, across a restart, after the delay',
        () async {
      final storage = CountingStorage();
      await ProcessedEnvelopeLog(storage: storage, writeDelay: delay)
          .add('env-1');
      await Future<void>.delayed(delay * 3);

      expect(await ProcessedEnvelopeLog(storage: storage).contains('env-1'),
          isTrue);
    });
  });
}
