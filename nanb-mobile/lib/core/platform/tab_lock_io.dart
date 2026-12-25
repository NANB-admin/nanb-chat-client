import 'tab_lock.dart';

/// There are no tabs outside a browser.
TabLock createTabLock() => _AlwaysGranted();

class _AlwaysGranted implements TabLock {
  @override
  Future<bool> tryAcquire() async => true;

  @override
  Future<void> takeOver() async {}
}
