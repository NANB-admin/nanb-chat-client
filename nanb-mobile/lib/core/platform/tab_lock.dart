/// Lets one instance of the app at a time run against this browser's storage.
/// Two tabs share a device id, so the server delivers to only one of them, and
/// they share the MLS store, which two writers would corrupt.
abstract class TabLock {
  /// Takes the lock if nobody holds it.
  Future<bool> tryAcquire();

  /// Takes the lock from whoever holds it.
  Future<void> takeOver();
}
