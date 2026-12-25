import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/push/handled_envelope_log.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';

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

  group('HandledEnvelopeLog write delay', () {
    test('folds a burst of acks into one storage write', () async {
      final storage = CountingStorage();
      final log = HandledEnvelopeLog(storage: storage, writeDelay: delay);

      for (var i = 0; i < 20; i++) {
        await log.record(['env-$i']);
      }
      await Future<void>.delayed(delay * 3);

      expect(storage.writes, 1);
    });

    test('mirrors every id of the burst once the delay elapses', () async {
      final storage = CountingStorage();
      final log = HandledEnvelopeLog(storage: storage, writeDelay: delay);

      await log.record(['a']);
      await log.record(['b']);
      await Future<void>.delayed(delay * 3);

      expect(await HandledEnvelopeLog.read(storage), containsAll(['a', 'b']));
    });

    test('flush persists the pending window immediately', () async {
      final storage = CountingStorage();
      final log = HandledEnvelopeLog(storage: storage, writeDelay: delay);
      await log.record(['a']);

      await log.flush();

      expect(await HandledEnvelopeLog.read(storage), contains('a'));
    });
  });
}
