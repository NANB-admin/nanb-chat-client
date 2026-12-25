import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/history_expectation_store.dart';

void main() {
  late SecureStorageInMemory storage;
  late DateTime now;

  HistoryExpectationStore store() =>
      HistoryExpectationStore(storage, now: () => now);

  setUp(() {
    storage = SecureStorageInMemory();
    now = DateTime(2026, 1, 1, 12);
  });

  test('nothing is expected on a device that never linked', () async {
    final s = store();
    await s.load();

    expect(s.pending, isFalse);
  });

  test('history is expected right after expect()', () async {
    final s = store();
    await s.expect();

    expect(s.pending, isTrue);
  });

  test('the expectation survives a restart inside the window', () async {
    await store().expect();
    now = now.add(const Duration(minutes: 1));
    final restarted = store();
    await restarted.load();

    expect(restarted.pending, isTrue);
  });

  test('a restart does not start the wait over', () async {
    await store().expect();
    now = now.add(const Duration(minutes: 1));
    final restarted = store();
    await restarted.load();
    now = now.add(const Duration(minutes: 1, seconds: 1));

    expect(restarted.pending, isFalse);
  });

  test('a passed deadline is dropped on load', () async {
    await store().expect();
    now = now.add(const Duration(minutes: 3));
    await store().load();
    now = now.subtract(const Duration(minutes: 3));
    final again = store();
    await again.load();

    expect(again.pending, isFalse);
  });

  test('a clock set back does not stretch the wait', () async {
    final s = store();
    await s.expect();
    now = now.subtract(const Duration(hours: 1));

    expect(s.pending, isFalse);
  });

  test('end() stops the wait across restarts', () async {
    await store().expect();
    await store().end();
    final restarted = store();
    await restarted.load();

    expect(restarted.pending, isFalse);
  });
}
