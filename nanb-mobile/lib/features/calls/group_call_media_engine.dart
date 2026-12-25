import 'call_media_engine.dart';

/// A state change on ONE peer link of a group call.
typedef GroupPeerConnectionState = ({
  String peerId,
  CallConnectionState state,
});

/// A locally gathered ICE candidate for ONE peer link.
typedef GroupPeerIceCandidate = ({
  String peerId,
  Map<String, dynamic> candidate,
});

/// The media side of a group (mesh) voice call: ONE microphone capture shared
/// by a peer connection per remote participant. Deliberately free of any call
/// state so GroupCallController stays unit-testable without a media stack.
///
/// Peers are keyed by an opaque `peerId` (the remote device id). Per-peer
/// methods never touch another peer.
abstract class GroupCallMediaEngine {
  /// Acquire the microphone once and load ICE (TURN) config. Throws when media
  /// can not start (permission denied, no TURN) — the controller ends the call.
  Future<void> start();

  /// Open a peer connection for [peerId], sending the shared local audio.
  Future<void> addPeer(String peerId);

  /// Close and forget [peerId]'s connection. Idempotent.
  Future<void> removePeer(String peerId);

  Future<String> createOffer(String peerId);
  Future<String> createAnswer(String peerId, String remoteOffer);
  Future<void> acceptAnswer(String peerId, String remoteAnswer);

  /// Re-gather relay candidates for [peerId] and return a fresh offer.
  Future<String> restartIce(String peerId);

  Future<void> addRemoteIce(String peerId, Map<String, dynamic> candidate);

  Stream<GroupPeerIceCandidate> get localIceCandidates;
  Stream<GroupPeerConnectionState> get peerConnectionState;

  Future<void> setMicMuted(bool muted);
  Future<void> setSpeakerOn(bool on);

  /// Tear everything down. Idempotent.
  Future<void> close();
}
