import 'package:flutter/foundation.dart';

/// How one remote participant's media link is doing inside a group call.
enum GroupCallPeerState {
  /// They are in the call; our peer connection to them is being negotiated.
  connecting,

  /// Audio is flowing to/from them.
  connected,

  /// The link could not be established (or dropped for good). They may still be
  /// in the call from everybody else's point of view.
  failed,
}

/// One remote participant (one DEVICE — a person on two devices can only answer
/// on one, so device == participant for the call's lifetime).
@immutable
class GroupCallParticipant {
  const GroupCallParticipant({
    required this.deviceId,
    required this.accountId,
    required this.username,
    this.state = GroupCallPeerState.connecting,
  });

  final String deviceId;
  final String accountId;
  final String username;
  final GroupCallPeerState state;

  GroupCallParticipant copyWith({GroupCallPeerState? state}) =>
      GroupCallParticipant(
        deviceId: deviceId,
        accountId: accountId,
        username: username,
        state: state ?? this.state,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GroupCallParticipant &&
          deviceId == other.deviceId &&
          accountId == other.accountId &&
          username == other.username &&
          state == other.state;

  @override
  int get hashCode => Object.hash(deviceId, accountId, username, state);
}
