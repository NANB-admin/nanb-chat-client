/// A database whose writes reach disk some time after the call that made them
/// returns. Anything that gives up the only other copy of the data (acking an
/// envelope) must await [flush] first.
abstract class DurableWrites {
  /// Completes once every change so far is on disk; throws if it can't be.
  Future<void> flush();
}
