import 'dart:async';

import 'models/web_db_write.dart';
import 'web_db_store.dart';

/// Coalesces committed writes and hands them to a [WebDbStore] in batches, so a
/// burst of message inserts becomes ONE backend transaction. Later writes to the
/// same (table, key) replace earlier ones. Batches reach the store strictly in
/// order.
class WebWriteQueue {
  WebWriteQueue(this._store, {this.delay = const Duration(milliseconds: 25)});

  final WebDbStore _store;

  /// How long a first write waits for company before the batch is flushed.
  final Duration delay;

  final Map<String, WebDbWrite> _pending = {};
  Timer? _timer;
  Future<void> _tail = Future<void>.value();

  /// Bumped by [clearAll], so a batch that fails afterwards isn't put back.
  int _generation = 0;

  /// How long after a failed batch it is tried again.
  static const Duration retryDelay = Duration(seconds: 1);

  /// After this many failed batches in a row, rows are written one by one, so
  /// that one the store can't take doesn't hold up all the others (and with
  /// them every ack).
  static const int isolateAfter = 3;
  int _failures = 0;

  /// Rows the store refused while taking others. Not part of [flush]'s outcome;
  /// tried again after each batch that lands.
  final Map<String, WebDbWrite> _refused = {};

  /// The most recent backend failure of a timer-driven flush (cleared by a
  /// successful flush). Explicit [flush] calls rethrow instead.
  Object? lastError;

  void enqueue(Iterable<WebDbWrite> writes) {
    for (final w in writes) {
      final id = '${w.table}\u0000${w.key}';
      // Remove first so the entry moves to the end: replay order stays the
      // order of the LAST write to each key.
      _pending.remove(id);
      _refused.remove(id);
      _pending[id] = w;
    }
    _schedule(delay);
  }

  void _schedule(Duration after) {
    if (_pending.isEmpty || _timer != null) return;
    _timer = Timer(after, () {
      _timer = null;
      unawaited(flush().catchError((Object e) {
        lastError = e;
      }));
    });
  }

  /// Writes everything pending to the store and waits for it (and for any batch
  /// already in flight) to land.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    // The batch is taken when its turn comes, so one that failed just before
    // goes out again with it, and never after a newer write to the same key.
    _tail = _tail.then((_) => _writePending());
    final done = _tail;
    // Keep the chain alive after a failure so later batches still run.
    _tail = done.catchError((Object _) {});
    return done.then((_) {
      lastError = null;
    });
  }

  Future<void> _writePending() async {
    if (_pending.isEmpty) return;
    final generation = _generation;
    final batch = Map<String, WebDbWrite>.of(_pending);
    _pending.clear();
    try {
      await _store.applyWrites(batch.values.toList(growable: false));
    } catch (e) {
      if (generation != _generation) rethrow;
      if (++_failures >= isolateAfter) {
        final refused = await _writeEach(batch);
        if (generation != _generation) rethrow;
        // Some landed, so the store works and these rows are the trouble.
        if (refused.length < batch.length) {
          _failures = 0;
          _refused.addAll(refused
            ..removeWhere((id, _) => _pending.containsKey(id)));
          return;
        }
        // A lone row can't be told apart from a dead store until another joins.
      }
      // Put back under whatever was written while this one was in flight.
      final newer = Map<String, WebDbWrite>.of(_pending);
      _pending
        ..clear()
        ..addAll(batch)
        ..removeWhere((id, _) => newer.containsKey(id))
        ..addAll(newer);
      _schedule(retryDelay);
      rethrow;
    }
    _failures = 0;
    if (_refused.isEmpty) return;
    final again = Map<String, WebDbWrite>.of(_refused);
    final still = await _writeEach(again);
    for (final id in again.keys) {
      if (!still.containsKey(id)) _refused.remove(id);
    }
  }

  /// Writes [rows] one at a time and returns those the store would not take.
  Future<Map<String, WebDbWrite>> _writeEach(
      Map<String, WebDbWrite> rows) async {
    final refused = <String, WebDbWrite>{};
    for (final row in rows.entries) {
      try {
        await _store.applyWrites([row.value]);
      } catch (_) {
        refused[row.key] = row.value;
      }
    }
    return refused;
  }

  /// Drops everything pending and wipes the store, after any in-flight batch.
  Future<void> clearAll({bool destroy = false}) {
    _timer?.cancel();
    _timer = null;
    _generation++;
    _pending.clear();
    _refused.clear();
    _failures = 0;
    _tail = _tail.then((_) => destroy ? _store.destroy() : _store.clear());
    final done = _tail;
    _tail = done.catchError((Object _) {});
    return done;
  }
}
