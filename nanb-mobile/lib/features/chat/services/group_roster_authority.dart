import '../models/conversation.dart';
import '../models/conversation_kind.dart';
import '../models/group_member.dart';
import '../models/group_roster_decision.dart';
import '../models/system_event.dart';

/// Decides how much of an inbound group_info roster broadcast to trust.
///
/// The roster rides inside an MLS application message, which proves only that
/// the sender is *a member* of the group — not that they may rewrite it. So:
///
///  * A CURRENT admin (by account, as known locally BEFORE the change) may
///    change anything.
///  * Any other member may only announce additional devices of THEIR OWN
///    account (the designated adder pulling a freshly-linked device in); the
///    admin flags, existing rows, name and avatar are kept as they were.
///  * A device that has no roster yet (brand-new group via Welcome, or a newly
///    linked own device) accepts a first roster only from one of our own
///    devices or from a sender the roster itself names as an admin — the
///    creator's first broadcast. The Welcome carries no sender identity, so
///    this bootstrap window cannot be closed further without a signed device
///    identity.
///  * Rows naming a device that is not a leaf of the MLS group are dropped.
class GroupRosterAuthority {
  GroupRosterAuthority({
    required Future<Set<String>> Function(String groupId) mlsMemberDeviceIds,
  }) : _mlsMemberDeviceIds = mlsMemberDeviceIds;

  final Future<Set<String>> Function(String groupId) _mlsMemberDeviceIds;

  Future<GroupRosterDecision> evaluate({
    required Conversation convo,
    required String senderDeviceId,
    required String? selfAccountId,
    required SystemEvent event,
  }) async {
    final isGroupRow = convo.kind == ConversationKind.group;
    // A group message that raced its Welcome can leave a 1:1 stub under the
    // group id; that is the only non-group row a roster may land on.
    if (!isGroupRow && !convo.id.startsWith('group:')) {
      return const GroupRosterDecision.reject();
    }
    final proposed = event.members ?? const <GroupInfoMember>[];
    final mls = await _safeMlsDevices(convo.id);
    final known = isGroupRow ? convo.members : const <GroupMember>[];

    if (known.isEmpty) {
      return _bootstrap(proposed, mls, senderDeviceId, selfAccountId);
    }

    final senderRows = known.where((m) => m.deviceId == senderDeviceId);
    final senderAccount =
        senderRows.isEmpty ? null : senderRows.first.accountId;
    if (senderAccount == null) {
      // Not a device we know in this group: nothing it says can be checked.
      return const GroupRosterDecision.reject();
    }
    if (convo.isGroupAdminAccount(senderAccount)) {
      return GroupRosterDecision(
          GroupRosterVerdict.applyFull, _filter(proposed, mls));
    }

    // Non-admin member: own-account device additions only.
    final knownIds = {for (final m in known) m.deviceId};
    final additions = _filter(proposed, mls)
        .where((p) =>
            p.accountId == senderAccount && !knownIds.contains(p.deviceId))
        .map((p) => GroupInfoMember(
              accountId: p.accountId,
              username: p.username,
              deviceId: p.deviceId,
              identityPubKey: p.identityPubKey,
              x25519PubKey: p.x25519PubKey,
              isAdmin: false,
            ))
        .toList();
    if (additions.isEmpty) return const GroupRosterDecision.reject();
    return GroupRosterDecision(GroupRosterVerdict.applyOwnDeviceAdditions, [
      for (final m in known)
        GroupInfoMember(
          accountId: m.accountId,
          username: m.username,
          deviceId: m.deviceId,
          identityPubKey: m.identityPubKey,
          x25519PubKey: m.x25519PubKey,
          isAdmin: m.isAdmin,
        ),
      ...additions,
    ]);
  }

  GroupRosterDecision _bootstrap(
    List<GroupInfoMember> proposed,
    Set<String>? mls,
    String senderDeviceId,
    String? selfAccountId,
  ) {
    final rows = proposed.where((p) => p.deviceId == senderDeviceId);
    if (rows.isEmpty) return const GroupRosterDecision.reject();
    final senderAccount = rows.first.accountId;
    final ownDevice = selfAccountId != null && senderAccount == selfAccountId;
    final namedAdmin = proposed
        .any((p) => p.accountId == senderAccount && p.isAdmin);
    if (!ownDevice && !namedAdmin) return const GroupRosterDecision.reject();
    return GroupRosterDecision(
        GroupRosterVerdict.applyFull, _filter(proposed, mls));
  }

  /// Keeps only rows whose device is a leaf of the MLS group; when the MLS
  /// state is unavailable (null) the roster is passed through unfiltered.
  List<GroupInfoMember> _filter(
          List<GroupInfoMember> rows, Set<String>? mls) =>
      mls == null ? rows : rows.where((r) => mls.contains(r.deviceId)).toList();

  Future<Set<String>?> _safeMlsDevices(String groupId) async {
    try {
      final ids = await _mlsMemberDeviceIds(groupId);
      return ids.isEmpty ? null : ids;
    } catch (_) {
      return null;
    }
  }
}
