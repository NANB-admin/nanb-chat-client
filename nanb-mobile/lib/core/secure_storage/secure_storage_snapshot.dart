/// A short-lived, in-memory snapshot of everything in secure storage, used to
/// make the burst of reads at app start cheap.
///
/// Why: on Android, `flutter_secure_storage` (9.2.x) re-initialises its
/// EncryptedSharedPreferences — Keystore master key + Tink keyset — on EVERY
/// call, so each read costs a few hundred ms on a mid-range phone, and a cold
/// start does a dozen of them (prefs, session, device keys, DB key, MLS seed…).
/// One bulk read pays that once; every read in the next [window] is then free.
///
/// Staleness is bounded three ways: the snapshot is only trusted for [window]
/// after the first read; this isolate's own writes/deletes are applied to it, so
/// it never contradicts what this isolate wrote; and after the window every read
/// goes to the real store again (and the secrets are dropped from memory). A
/// write by ANOTHER isolate inside the window (the push background isolate) is
/// the only thing it can miss, which at cold start does not happen.
class SecureStorageSnapshot {
  SecureStorageSnapshot({
    required Future<Map<String, String>> Function() loadAll,
    this.window = const Duration(seconds: 8),
    DateTime Function()? now,
  })  : _loadAll = loadAll,
        _now = now ?? DateTime.now;

  final Future<Map<String, String>> Function() _loadAll;
  final DateTime Function() _now;

  /// How long after the first read the snapshot may answer reads.
  final Duration window;

  DateTime? _startedAt;
  Future<void>? _loading;
  Map<String, String>? _data;

  bool get _expired {
    final started = _startedAt;
    return started != null && _now().difference(started) > window;
  }

  /// The value of [key] if the snapshot can answer ([hit] true; [value] null
  /// means the key is absent), else [hit] false and the caller reads the store.
  Future<({bool hit, String? value})> lookup(String key) async {
    if (_expired) {
      _data = null;
      _loading = null;
      return (hit: false, value: null);
    }
    if (_loading == null) {
      _startedAt = _now();
      _loading = _loadAll().then<void>((all) {
        _data = Map<String, String>.of(all);
      }).catchError((Object _) {
        _data = null; // unreadable in bulk: fall back to per-key reads
      });
    }
    // A write applied while the bulk read was in flight re-chains [_loading];
    // wait for the latest link so that write is visible to this lookup.
    Future<void>? waited;
    do {
      waited = _loading;
      await waited;
    } while (!identical(waited, _loading));
    final data = _data;
    if (data == null) return (hit: false, value: null);
    return (hit: true, value: data[key]);
  }

  /// Keeps the snapshot consistent with a write this isolate just made.
  void applyWrite(String key, String value) =>
      _chain((data) => data[key] = value);

  /// Keeps the snapshot consistent with a delete this isolate just made.
  void applyDelete(String key) => _chain((data) => data.remove(key));

  /// Keeps the snapshot consistent with a clear this isolate just made.
  void applyClear() => _chain((data) => data.clear());

  // Applied after any in-flight bulk load, so a write made while it was reading
  // is never overwritten by the older bulk result.
  void _chain(void Function(Map<String, String> data) change) {
    final loading = _loading;
    if (loading == null) return;
    _loading = loading.then<void>((_) {
      final data = _data;
      if (data != null) change(data);
    });
  }
}
