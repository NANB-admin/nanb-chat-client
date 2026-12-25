import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/db/web/in_memory_web_db_store.dart';
import 'package:nanb_chat/core/db/web/models/web_db_write.dart';
import 'package:nanb_chat/core/db/web/web_write_queue.dart';

class _FailsOnce extends InMemoryWebDbStore {
  bool failNext = true;

  @override
  Future<void> applyWrites(List<WebDbWrite> writes) async {
    if (failNext) {
      failNext = false;
      throw StateError('quota');
    }
    await super.applyWrites(writes);
  }
}

class _RejectsKey extends InMemoryWebDbStore {
  _RejectsKey(this.bad);

  final String bad;

  @override
  Future<void> applyWrites(List<WebDbWrite> writes) async {
    if (writes.any((w) => w.key == bad)) throw StateError('unstorable');
    await super.applyWrites(writes);
  }
}

class _Down extends InMemoryWebDbStore {
  @override
  Future<void> applyWrites(List<WebDbWrite> writes) async =>
      throw StateError('closed');
}

Future<void> _fail(WebWriteQueue queue, int times) async {
  for (var i = 0; i < times; i++) {
    await queue.flush().catchError((Object _) {});
  }
}

WebDbWrite _write(String key, int v) => WebDbWrite('messages', key, {'v': v});

void main() {
  late _FailsOnce store;
  late WebWriteQueue queue;

  setUp(() {
    store = _FailsOnce();
    queue = WebWriteQueue(store, delay: const Duration(hours: 1));
  });

  test('a flush whose batch fails throws', () async {
    queue.enqueue([_write('a', 1)]);

    await expectLater(queue.flush(), throwsStateError);
  });

  test('a failed batch is written by the next flush', () async {
    queue.enqueue([_write('a', 1)]);
    await queue.flush().catchError((Object _) {});

    await queue.flush();

    expect((await store.loadAll())['messages']?['a'], {'v': 1});
  });

  test('a newer write to the same key wins over the failed one', () async {
    queue.enqueue([_write('a', 1)]);
    final failing = queue.flush().catchError((Object _) {});
    queue.enqueue([_write('a', 2)]);
    await failing;

    await queue.flush();

    expect((await store.loadAll())['messages']?['a'], {'v': 2});
  });

  test('one unstorable row stops blocking the others', () async {
    final rejecting = _RejectsKey('bad');
    final isolating = WebWriteQueue(rejecting, delay: const Duration(hours: 1));
    isolating.enqueue([_write('bad', 1), _write('good', 2)]);

    await _fail(isolating, WebWriteQueue.isolateAfter);
    await isolating.flush();

    expect((await rejecting.loadAll())['messages']?.keys, ['good']);
  });

  test('a row that joins an unstorable one is flushed', () async {
    final rejecting = _RejectsKey('bad');
    final isolating = WebWriteQueue(rejecting, delay: const Duration(hours: 1));
    isolating.enqueue([_write('bad', 1)]);
    await _fail(isolating, WebWriteQueue.isolateAfter);

    isolating.enqueue([_write('good', 2)]);

    await expectLater(isolating.flush(), completes);
  });

  test('a store that takes nothing keeps failing the flush', () async {
    final down = WebWriteQueue(_Down(), delay: const Duration(hours: 1));
    down.enqueue([_write('a', 1), _write('b', 2)]);

    await _fail(down, WebWriteQueue.isolateAfter);

    await expectLater(down.flush(), throwsStateError);
  });
}
