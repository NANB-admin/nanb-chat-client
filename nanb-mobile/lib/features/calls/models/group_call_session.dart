import 'package:flutter/foundation.dart';

import 'call_session.dart';
import 'call_signal.dart';
import 'group_call_participant.dart';

/// Lifecycle of the local user's part in a group call.
///
///   outgoingRinging ─▶ active ─▶ ended   (we started it; stays "ringing" until
///                                         somebody else joins)
///   incomingRinging ─▶ active ─▶ ended
///                  └─────────▶ ended     (declined / missed)
enum GroupCallStatus { outgoingRinging, incomingRinging, active, ended }

/// Immutable snapshot of the single group call this device is in (or is being
/// rung for). The GroupCallController replaces it on every transition.
@immutable
class GroupCallSession {
  const GroupCallSession({
    required this.callId,
    required this.conversationId,
    required this.groupName,
    required this.direction,
    required this.status,
    required this.startedAt,
    this.callerName = '',
    this.participants = const [],
    this.micMuted = false,
    this.speakerOn = false,
    this.endReason,
    this.connectedAt,
  });

  final String callId;
  final String conversationId;
  final String groupName;
  final CallDirection direction;
  final GroupCallStatus status;
  final DateTime startedAt;

  /// Who rang us (incoming) — shown on the ring screen.
  final String callerName;

  /// Everyone ELSE currently in the call (never includes this device).
  final List<GroupCallParticipant> participants;

  final bool micMuted;
  final bool speakerOn;
  final CallEndReason? endReason;

  /// When this device first became [GroupCallStatus.active].
  final DateTime? connectedAt;

  bool get isLive => status != GroupCallStatus.ended;
  bool get isRinging =>
      status == GroupCallStatus.outgoingRinging ||
      status == GroupCallStatus.incomingRinging;

  GroupCallSession copyWith({
    GroupCallStatus? status,
    List<GroupCallParticipant>? participants,
    bool? micMuted,
    bool? speakerOn,
    CallEndReason? endReason,
    DateTime? connectedAt,
  }) =>
      GroupCallSession(
        callId: callId,
        conversationId: conversationId,
        groupName: groupName,
        direction: direction,
        status: status ?? this.status,
        startedAt: startedAt,
        callerName: callerName,
        participants: participants ?? this.participants,
        micMuted: micMuted ?? this.micMuted,
        speakerOn: speakerOn ?? this.speakerOn,
        endReason: endReason ?? this.endReason,
        connectedAt: connectedAt ?? this.connectedAt,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GroupCallSession &&
          callId == other.callId &&
          conversationId == other.conversationId &&
          direction == other.direction &&
          status == other.status &&
          listEquals(participants, other.participants) &&
          micMuted == other.micMuted &&
          speakerOn == other.speakerOn &&
          endReason == other.endReason &&
          connectedAt == other.connectedAt;

  @override
  int get hashCode => Object.hash(callId, conversationId, direction, status,
      Object.hashAll(participants), micMuted, speakerOn, endReason, connectedAt);
}
