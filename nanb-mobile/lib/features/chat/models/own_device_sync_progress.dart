/// How far this device is through handing its chats to a newly linked device
/// of the same account: adding it to every conversation, then sending each
/// one's recent history. Shown on the phone so the user keeps the app open.
class OwnDeviceSyncProgress {
  const OwnDeviceSyncProgress({required this.done, required this.total});

  /// Steps finished (one add + one history hand-off per conversation).
  final int done;

  /// Steps in this hand-off.
  final int total;

  double get fraction => total == 0 ? 1 : (done / total).clamp(0, 1);

  OwnDeviceSyncProgress advanced() =>
      OwnDeviceSyncProgress(done: done + 1, total: total);
}
