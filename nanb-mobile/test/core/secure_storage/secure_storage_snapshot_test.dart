import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage_snapshot.dart';

void main() {
  late DateTime clock;
  late int loads;
  late Map<String, String> store;

  SecureStorageSnapshot build({Future<Map<String, String>> Function()? loadAll}) {
    return SecureStorageSnapshot(
      loadAll: loadAll ??
          () async {
            loads++;
            return Map<String, String>.of(store);
          },
      now: () => clock,
    );
  }

  setUp(() {
    clock = DateTime(2026, 11, 15, 12);
    loads = 0;
    store = {'session': 'abc', 'prefs': '{}'};
  });

  test('the first lookup answers from the bulk read', () async {
    final found = await build().lookup('session');

    expect(found.value, 'abc');
  });

  test('a stored key is reported as a hit', () async {
    final found = await build().lookup('session');

    expect(found.hit, isTrue);
  });

  test('a key that is not stored is a hit with no value', () async {
    final found = await build().lookup('missing');

    expect((found.hit, found.value), (true, null));
  });

  test('many lookups share one bulk read', () async {
    final snapshot = build();

    await snapshot.lookup('session');
    await snapshot.lookup('prefs');
    await snapshot.lookup('missing');

    expect(loads, 1);
  });

  test('after the window the snapshot no longer answers', () async {
    final snapshot = build();
    await snapshot.lookup('session');

    clock = clock.add(const Duration(seconds: 9));
    final found = await snapshot.lookup('session');

    expect(found.hit, isFalse);
  });

  test('inside the window it still answers', () async {
    final snapshot = build();
    await snapshot.lookup('session');

    clock = clock.add(const Duration(seconds: 7));
    final found = await snapshot.lookup('session');

    expect(found.hit, isTrue);
  });

  test('a write made after loading is visible to later lookups', () async {
    final snapshot = build();
    await snapshot.lookup('session');

    snapshot.applyWrite('session', 'new');

    expect((await snapshot.lookup('session')).value, 'new');
  });

  test('a delete made after loading is visible to later lookups', () async {
    final snapshot = build();
    await snapshot.lookup('session');

    snapshot.applyDelete('session');

    expect((await snapshot.lookup('session')).value, isNull);
  });

  test('a clear empties every key', () async {
    final snapshot = build();
    await snapshot.lookup('session');

    snapshot.applyClear();

    expect((await snapshot.lookup('prefs')).value, isNull);
  });

  test('a write made while the bulk read is in flight is not overwritten',
      () async {
    final gate = Completer<Map<String, String>>();
    final snapshot = build(loadAll: () => gate.future);
    final pending = snapshot.lookup('session');

    snapshot.applyWrite('session', 'new');
    gate.complete({'session': 'old'});

    expect((await pending).value, 'new');
  });

  test('a failed bulk read falls back to per-key reads', () async {
    final snapshot = build(loadAll: () async => throw StateError('keystore'));

    final found = await snapshot.lookup('session');

    expect(found.hit, isFalse);
  });
}
