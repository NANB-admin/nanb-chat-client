import '../models/group_member.dart';

/// Keeps a group administrable after its admins leave. Every device computes
/// this from its own member list, so all of them pick the same account.
class GroupAdminSuccession {
  const GroupAdminSuccession._();

  /// [remaining] unchanged while it still holds an admin; otherwise the account
  /// with the smallest id is made one.
  static List<GroupMember> ensureAdmin(List<GroupMember> remaining) {
    if (remaining.isEmpty || remaining.any((m) => m.isAdmin)) return remaining;
    final heir = remaining
        .map((m) => m.accountId)
        .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    return [
      for (final m in remaining)
        m.accountId != heir
            ? m
            : GroupMember(
                accountId: m.accountId,
                username: m.username,
                deviceId: m.deviceId,
                identityPubKey: m.identityPubKey,
                x25519PubKey: m.x25519PubKey,
                isAdmin: true,
                isSelf: m.isSelf,
              ),
    ];
  }
}
