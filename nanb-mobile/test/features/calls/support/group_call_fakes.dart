import 'dart:async';

import 'package:nanb_chat/features/calls/call_media_engine.dart';
import 'package:nanb_chat/features/calls/group_call_controller.dart';
import 'package:nanb_chat/features/calls/group_call_media_engine.dart';
import 'package:nanb_chat/features/calls/group_call_transport.dart';
import 'package:nanb_chat/features/calls/models/call_signal.dart';
import 'package:nanb_chat/features/chat/models/group_member.dart';

const String groupId = 'group:test';

GroupMember member(String name, String device, {String? account}) =>
    GroupMember(
      accountId: account ?? 'acct-$name',
      username: name,
      deviceId: device,
      identityPubKey: const [],
      x25519PubKey: const [],
      isAdmin: false,
      isSelf: false,
    );

/// Alice(a1) Bob(b1, plus a second device b2) Carol(c1) — ids sort a1 < b1 < c1.
final List<GroupMember> trio = [
  member('alice', 'a1'),
  member('bob', 'b1'),
  member('bob', 'b2'),
  member('carol', 'c1'),
];

/// Engine fake: records per-peer calls; a peer "connects" once its SDP
/// exchange completes on this side (offerer: acceptAnswer, answerer:
/// createAnswer), like a real relay path would.
class FakeGroupEngine implements GroupCallMediaEngine {
  bool failStart = false;
  bool started = false;
  bool closed = false;
  bool micMuted = false;
  final List<String> peers = [];
  final List<String> removed = [];
  final List<String> offersMadeFor = [];
  final Map<String, List<Map<String, dynamic>>> remoteIce = {};
  final _ice = StreamController<GroupPeerIceCandidate>.broadcast();
  final _conn = StreamController<GroupPeerConnectionState>.broadcast();

  void _connect(String peerId) => scheduleMicrotask(
      () => _conn.add((peerId: peerId, state: CallConnectionState.connected)));

  void emitState(String peerId, CallConnectionState s) =>
      _conn.add((peerId: peerId, state: s));

  @override
  Future<void> start() async {
    if (failStart) throw StateError('mic denied');
    started = true;
  }

  @override
  Future<void> addPeer(String peerId) async => peers.add(peerId);

  @override
  Future<void> removePeer(String peerId) async => removed.add(peerId);

  @override
  Future<String> createOffer(String peerId) async {
    offersMadeFor.add(peerId);
    return 'offer-to-$peerId';
  }

  @override
  Future<String> createAnswer(String peerId, String remoteOffer) async {
    _connect(peerId);
    return 'answer-to-$peerId';
  }

  @override
  Future<void> acceptAnswer(String peerId, String remoteAnswer) async =>
      _connect(peerId);

  @override
  Future<String> restartIce(String peerId) async => 'restart-$peerId';

  @override
  Future<void> addRemoteIce(
          String peerId, Map<String, dynamic> candidate) async =>
      remoteIce.putIfAbsent(peerId, () => []).add(candidate);

  @override
  Stream<GroupPeerIceCandidate> get localIceCandidates => _ice.stream;

  @override
  Stream<GroupPeerConnectionState> get peerConnectionState => _conn.stream;

  @override
  Future<void> setMicMuted(bool muted) async => micMuted = muted;

  @override
  Future<void> setSpeakerOn(bool on) async {}

  @override
  Future<void> close() async => closed = true;
}

/// One recorded send: (kind, target device or null, pushKind, signal).
typedef SentSignal = (String, String?, String?, CallSignal);

/// Transport fake that records, and optionally forwards to a [GroupCallBus].
class RecordingGroupTransport implements GroupCallTransport {
  RecordingGroupTransport({this.bus, this.selfDevice = ''});

  final GroupCallBus? bus;
  final String selfDevice;
  final List<SentSignal> sent = [];
  bool failInvite = false;

  Iterable<CallSignal> ofType(CallSignalType t) =>
      sent.where((s) => s.$4.type == t).map((s) => s.$4);

  @override
  Future<void> sendInvite({
    required String conversationId,
    required CallSignal signal,
  }) async {
    if (failInvite) throw StateError('offline');
    sent.add(('invite', null, 'call', signal));
    bus?.deliver(conversationId, selfDevice, null, signal);
  }

  @override
  Future<void> broadcast({
    required String conversationId,
    required CallSignal signal,
    String? pushKind,
  }) async {
    sent.add(('broadcast', null, pushKind, signal));
    bus?.deliver(conversationId, selfDevice, null, signal);
  }

  @override
  Future<void> sendToDevice({
    required String conversationId,
    required String toDeviceId,
    required CallSignal signal,
  }) async {
    sent.add(('device', toDeviceId, null, signal));
    bus?.deliver(conversationId, selfDevice, toDeviceId, signal);
  }
}

/// In-memory group "server": delivers a signal to the addressed device (or to
/// every registered device but the sender), asynchronously like a real network.
class GroupCallBus {
  final Map<String, GroupCallController> controllers = {};

  void deliver(
      String conversationId, String from, String? to, CallSignal signal) {
    for (final entry in controllers.entries) {
      if (entry.key == from) continue;
      if (to != null && entry.key != to) continue;
      Future<void>(() => entry.value.handleSignal(signal,
          fromDeviceId: from, conversationId: conversationId));
    }
  }
}
