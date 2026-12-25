/// Finds the members of a 1:1's MLS group that belong to no active device:
/// a revoked web or phone whose leaf nobody took out. Every send still tries
/// to reach it, and its key material stays in the group.
///
/// Exactly ONE device removes them, so two removals can't fork the group: the
/// lowest active device, among the group's members, of the LEADER account (the
/// smaller account id, the same side that leads a rebuild). Pure and
/// deterministic, so every device reaches the same answer.
class DeadMemberFinder {
  const DeadMemberFinder._();

  /// The dead member ids this device should remove, or empty when there are
  /// none or another device is the one to act. [peerDeviceIds] must be a FRESH
  /// directory read taken after [memberDeviceIds]: a stale one could miss a
  /// device the peer just linked and remove it.
  static List<String> find({
    required Set<String> memberDeviceIds,
    required Set<String> myDeviceIds,
    required Set<String> peerDeviceIds,
    required String myDeviceId,
    required String myAccountId,
    required String peerAccountId,
  }) {
    if (peerDeviceIds.isEmpty || myAccountId.isEmpty || peerAccountId.isEmpty) {
      return const [];
    }
    if (myAccountId.compareTo(peerAccountId) > 0) return const [];
    final mineInGroup = [
      for (final id in myDeviceIds)
        if (memberDeviceIds.contains(id)) id,
    ]..sort();
    if (mineInGroup.isEmpty || mineInGroup.first != myDeviceId) return const [];
    return [
      for (final id in memberDeviceIds)
        if (!myDeviceIds.contains(id) && !peerDeviceIds.contains(id)) id,
    ]..sort();
  }
}
