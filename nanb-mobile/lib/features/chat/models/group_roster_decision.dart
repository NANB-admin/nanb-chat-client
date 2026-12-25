import 'package:flutter/foundation.dart';

import 'system_event.dart';

/// How much of a received group_info roster broadcast may be applied.
enum GroupRosterVerdict {
  /// Not authorised (or not applicable): drop the broadcast entirely.
  reject,

  /// Sent by an admin / the creator / an own device bootstrapping this device:
  /// name, avatar, epoch and the (MLS-filtered) roster may all be applied.
  applyFull,

  /// Sent by a non-admin member: only NEW device rows for that member's own
  /// account are honoured; the name, avatar, admin flags and every existing
  /// row stay as known locally.
  applyOwnDeviceAdditions,
}

/// Outcome of [GroupRosterAuthority.evaluate]: the verdict plus the roster the
/// caller may apply (already sanitised for the verdict).
@immutable
class GroupRosterDecision {
  const GroupRosterDecision(this.verdict, [this.roster = const []]);

  const GroupRosterDecision.reject()
      : verdict = GroupRosterVerdict.reject,
        roster = const [];

  final GroupRosterVerdict verdict;
  final List<GroupInfoMember> roster;

  bool get accepted => verdict != GroupRosterVerdict.reject;
}
