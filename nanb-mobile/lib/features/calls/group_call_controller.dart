import 'dart:async';

import 'package:flutter/foundation.dart';

import '../chat/models/group_member.dart';
import '../../core/push/push_kind.dart';
import 'group_call_media_engine.dart';
import 'group_call_peer_link.dart';
import 'group_call_transport.dart';
import 'models/call_session.dart';
import 'models/call_signal.dart';
import 'models/group_call_participant.dart';
import 'models/group_call_session.dart';

/// State machine for a GROUP voice call (audio only), as a full mesh: every
/// participant holds one peer connection to every other participant. That needs
/// no media server (so no new infrastructure and no weaker privacy than 1:1:
/// media stays relay-only SRTP over NANb's TURN) at the cost of N-1 uplinks, so
/// calls are capped at [maxParticipants].
///
/// Signalling rides the group's E2EE control path, reusing the 1:1 wire types:
///  - `invite` (group flag)  — the ring, to every member device;
///  - `accept`               — "I am in the call" (broadcast on join, and a
///                             directed hello to anyone new we learn about);
///  - `offer`/`answer`/`ice` — per pair, addressed to one device;
///  - `hangup` / `cancel`    — "I left" / "I gave up before anyone joined".
/// Each device tracks who is in the call from those signals alone, so a device
/// that is still ringing knows when the call is over without a server.
class GroupCallController extends ChangeNotifier {
  GroupCallController({
    required GroupCallMediaEngine Function() engineFactory,
    required GroupCallTransport transport,
    required bool Function(String conversationId) canCall,
    required List<GroupMember> Function(String conversationId) membersOf,
    required String Function(String conversationId) groupName,
    required String Function() selfDeviceId,
    required String Function() selfAccountId,
    required String Function() generateCallId,
    bool Function()? otherCallBusy,
    void Function(GroupCallSession ended)? onCallEnded,
    DateTime Function()? clock,
    Duration incomingRingTimeout = const Duration(seconds: 45),
    Duration outgoingRingTimeout = const Duration(seconds: 60),
    Duration aloneTimeout = const Duration(seconds: 45),
    Duration peerRetryInterval = const Duration(seconds: 15),
    Duration peerConnectTimeout = const Duration(seconds: 45),
    Duration peerRelinkDelay = const Duration(seconds: 2),
  })  : _engineFactory = engineFactory,
        _transport = transport,
        _canCall = canCall,
        _membersOf = membersOf,
        _groupName = groupName,
        _selfDeviceId = selfDeviceId,
        _selfAccountId = selfAccountId,
        _generateCallId = generateCallId,
        _otherCallBusy = otherCallBusy,
        _onCallEnded = onCallEnded,
        _now = clock ?? DateTime.now,
        _incomingRingTimeout = incomingRingTimeout,
        _outgoingRingTimeout = outgoingRingTimeout,
        _aloneTimeout = aloneTimeout,
        _peerRetryInterval = peerRetryInterval,
        _peerConnectTimeout = peerConnectTimeout,
        _peerRelinkDelay = peerRelinkDelay;

  /// Mesh cap, this device included.
  static const int maxParticipants = 8;

  final GroupCallMediaEngine Function() _engineFactory;
  final GroupCallTransport _transport;
  final bool Function(String conversationId) _canCall;
  final List<GroupMember> Function(String conversationId) _membersOf;
  final String Function(String conversationId) _groupName;
  final String Function() _selfDeviceId;
  final String Function() _selfAccountId;
  final String Function() _generateCallId;
  final bool Function()? _otherCallBusy;
  final void Function(GroupCallSession ended)? _onCallEnded;
  final DateTime Function() _now;
  final Duration _incomingRingTimeout;
  final Duration _outgoingRingTimeout;
  final Duration _aloneTimeout;
  final Duration _peerRetryInterval;
  final Duration _peerConnectTimeout;
  final Duration _peerRelinkDelay;

  /// How many times a FAILED peer link is rebuilt from scratch before that peer
  /// is given up on (and dropped from the call).
  static const int _maxPeerRelinks = 2;
  final Map<String, int> _peerRelinks = {};

  GroupCallSession? _session;
  GroupCallMediaEngine? _engine;
  Completer<void>? _engineStarted;
  StreamSubscription<GroupPeerIceCandidate>? _iceSub;
  StreamSubscription<GroupPeerConnectionState>? _connSub;

  /// Device ids currently IN the call (other than us), learned from signals.
  /// Seeded by the invite (the caller is in it).
  final Set<String> _present = {};
  final Map<String, GroupCallPeerLink> _links = {};
  final Map<String, GroupCallParticipant> _participants = {};
  final List<String> _stoppedCallIds = [];

  Timer? _ringTimer;
  Timer? _aloneTimer;

  /// The current group call, or null when idle.
  GroupCallSession? get current => _session;

  /// True while a live group call exists.
  bool get isBusy => _session?.isLive ?? false;

  // ── Outbound: user actions ────────────────────────────────────────────────

  /// Starts a group call in [conversationId], ringing every member device.
  Future<void> placeCall({required String conversationId}) async {
    if (isBusy || (_otherCallBusy?.call() ?? false)) return;
    if (!_canCall(conversationId)) return;
    final callId = _generateCallId();
    _session = GroupCallSession(
      callId: callId,
      conversationId: conversationId,
      groupName: _groupName(conversationId),
      direction: CallDirection.outgoing,
      status: GroupCallStatus.outgoingRinging,
      startedAt: _now(),
    );
    notifyListeners();
    if (!await _startEngine(callId)) return;
    try {
      await _transport.sendInvite(
        conversationId: conversationId,
        signal: CallSignal.invite(
          callId: callId,
          mediaKind: CallMediaKind.audio,
          fromDeviceId: _selfDeviceId(),
          group: true,
        ),
      );
    } catch (_) {
      await _end(CallEndReason.failed);
      return;
    }
    if (_session?.callId != callId) return;
    _ringTimer?.cancel();
    _ringTimer = Timer(_outgoingRingTimeout, () {
      if (_session?.status == GroupCallStatus.outgoingRinging) {
        unawaited(hangup());
      }
    });
  }

  /// Answer the ringing call: join the mesh.
  Future<void> accept() async {
    final s = _session;
    if (s == null || s.status != GroupCallStatus.incomingRinging) return;
    if (_present.length >= maxParticipants - 1) {
      await _end(CallEndReason.failed); // call is full
      return;
    }
    _ringTimer?.cancel();
    _session = s.copyWith(status: GroupCallStatus.active);
    notifyListeners();
    if (!await _startEngine(s.callId)) return;
    await _joined(s);
  }

  /// Decline locally. Nobody is told: a group ring is not a 1:1 invitation that
  /// needs an answer, and the others should not learn who declined.
  Future<void> decline() async {
    final s = _session;
    if (s == null || s.status != GroupCallStatus.incomingRinging) return;
    _rememberStopped(s.callId);
    await _end(CallEndReason.declined);
  }

  /// Leave the call (or, while ringing out, cancel it).
  Future<void> hangup() async {
    final s = _session;
    if (s == null || !s.isLive) return;
    if (s.status == GroupCallStatus.incomingRinging) {
      await decline();
      return;
    }
    final nobodyJoined = s.status == GroupCallStatus.outgoingRinging;
    await _end(CallEndReason.hangup);
    // Local teardown is final; the notice to the others is best-effort.
    _detached(() => _transport.broadcast(
          conversationId: s.conversationId,
          signal: nobodyJoined
              ? CallSignal.cancel(s.callId)
              : CallSignal.hangup(s.callId),
          pushKind: nobodyJoined ? PushKind.callCancel : null,
        ));
  }

  Future<void> setMicMuted(bool muted) async {
    final s = _session;
    if (s == null || !s.isLive) return;
    await _engine?.setMicMuted(muted);
    _session = s.copyWith(micMuted: muted);
    notifyListeners();
  }

  Future<void> setSpeakerOn(bool on) async {
    final s = _session;
    if (s == null || !s.isLive) return;
    await _engine?.setSpeakerOn(on);
    _session = s.copyWith(speakerOn: on);
    notifyListeners();
  }

  /// Clears a terminal session so the UI can dismiss.
  void dismiss() {
    if (_session?.status == GroupCallStatus.ended) {
      _session = null;
      notifyListeners();
    }
  }

  // ── Inbound ───────────────────────────────────────────────────────────────

  /// Handle [sig] from [fromDeviceId] (authenticated by the transport) in the
  /// group [conversationId].
  Future<void> handleSignal(
    CallSignal sig, {
    required String fromDeviceId,
    required String conversationId,
  }) async {
    final sender = _memberDevice(conversationId, fromDeviceId);
    if (sender == null) return; // not a member of this group — ignore
    switch (sig.type) {
      case CallSignalType.invite:
        await _onInvite(sig, sender, conversationId);
      case CallSignalType.accept:
        await _onAccept(sig, sender, conversationId);
      case CallSignalType.offer:
        await _onNegotiation(sig, sender, conversationId,
            (l) => l.onOffer(sig));
      case CallSignalType.answer:
        await _onNegotiation(sig, sender, conversationId,
            (l) => l.onAnswer(sig));
      case CallSignalType.ice:
        await _onNegotiation(sig, sender, conversationId,
            (l) => l.onRemoteIce(sig.iceCandidates));
      case CallSignalType.hangup:
      case CallSignalType.cancel:
        await _onLeft(sig, sender);
      case CallSignalType.ringing:
      case CallSignalType.decline:
        break; // unused in group calls
    }
  }

  GroupMember? _memberDevice(String conversationId, String deviceId) {
    for (final m in _membersOf(conversationId)) {
      if (m.deviceId == deviceId) return m;
    }
    return null;
  }

  Future<void> _onInvite(
      CallSignal sig, GroupMember sender, String conversationId) async {
    if (!sig.group) return;
    if (_stoppedCallIds.contains(sig.callId)) return;
    // A re-delivery of the ring we already hold.
    if (_session?.isLive == true && _session!.callId == sig.callId) return;
    // Our own account on another device placed it: never ring ourselves.
    if (sender.accountId == _selfAccountId()) return;
    // Busy: ignore silently (a group ring is not answered, so no busy signal).
    if (isBusy || (_otherCallBusy?.call() ?? false)) return;
    if (!_canCall(conversationId)) return;

    _present
      ..clear()
      ..add(sender.deviceId);
    _participants.clear();
    _session = GroupCallSession(
      callId: sig.callId,
      conversationId: conversationId,
      groupName: _groupName(conversationId),
      direction: CallDirection.incoming,
      status: GroupCallStatus.incomingRinging,
      startedAt: _now(),
      callerName: sender.username,
    );
    notifyListeners();
    _ringTimer?.cancel();
    _ringTimer = Timer(_incomingRingTimeout, () {
      if (_session?.status == GroupCallStatus.incomingRinging) {
        unawaited(_end(CallEndReason.missed));
      }
    });
  }

  Future<void> _onAccept(
      CallSignal sig, GroupMember sender, String conversationId) async {
    final s = _session;
    if (s == null || !s.isLive || s.callId != sig.callId) return;
    if (sender.accountId == _selfAccountId()) {
      // Another of OUR devices answered: stop ringing here, no missed-call log.
      if (s.status == GroupCallStatus.incomingRinging) {
        _rememberStopped(s.callId);
        await _end(CallEndReason.answeredElsewhere);
      }
      return;
    }
    switch (s.status) {
      case GroupCallStatus.incomingRinging:
        _present.add(sender.deviceId); // we connect to them when we join
      case GroupCallStatus.outgoingRinging:
        // First joiner: the call is on.
        _ringTimer?.cancel();
        _session = s.copyWith(status: GroupCallStatus.active);
        notifyListeners();
        _present.add(sender.deviceId);
        await _linkTo(sender, greet: true);
      case GroupCallStatus.active:
        _present.add(sender.deviceId);
        await _linkTo(sender, greet: true);
      case GroupCallStatus.ended:
        break;
    }
  }

  Future<void> _onNegotiation(
    CallSignal sig,
    GroupMember sender,
    String conversationId,
    Future<void> Function(GroupCallPeerLink link) apply,
  ) async {
    final s = _session;
    if (s == null ||
        s.status != GroupCallStatus.active ||
        s.callId != sig.callId) {
      return;
    }
    if (sender.accountId == _selfAccountId()) return;
    // An offer can overtake the accept that introduces its sender.
    _present.add(sender.deviceId);
    final link = _links[sender.deviceId] ??
        await _linkTo(sender, greet: sig.type == CallSignalType.offer);
    if (link != null) await apply(link);
  }

  Future<void> _onLeft(CallSignal sig, GroupMember sender) async {
    final s = _session;
    if (s == null || !s.isLive || s.callId != sig.callId) return;
    _present.remove(sender.deviceId);
    if (s.status == GroupCallStatus.incomingRinging) {
      if (_present.isEmpty) {
        _rememberStopped(s.callId);
        await _end(CallEndReason.missed);
      }
      return;
    }
    await _dropLink(sender.deviceId);
  }

  // ── Mesh management ───────────────────────────────────────────────────────

  /// We are in the call: announce it and connect to everyone already here.
  Future<void> _joined(GroupCallSession s, {bool greet = true}) async {
    if (greet) {
      _detached(() => _transport.broadcast(
            conversationId: s.conversationId,
            signal: CallSignal.accept(
                callId: s.callId, fromDeviceId: _selfDeviceId()),
          ));
    }
    for (final id in _present.toList()) {
      final m = _memberDevice(s.conversationId, id);
      if (m != null) await _linkTo(m, greet: false);
    }
    _armAloneTimer();
  }

  /// Ensures a peer link to [peer]. [greet]: tell a device we have only just
  /// learned about that we are here, so it can link back (its own pair rule
  /// decides who offers).
  Future<GroupCallPeerLink?> _linkTo(GroupMember peer,
      {required bool greet}) async {
    final s = _session;
    final engine = _engine;
    if (s == null || s.status != GroupCallStatus.active || engine == null) {
      return null;
    }
    final existing = _links[peer.deviceId];
    if (existing != null) return existing;
    if (_links.length >= maxParticipants - 1) return null;
    await _engineStarted?.future;
    if (_session?.callId != s.callId || _engine == null) return null;

    final selfId = _selfDeviceId();
    final link = GroupCallPeerLink(
      peerId: peer.deviceId,
      isOfferer: selfId.compareTo(peer.deviceId) < 0,
      callId: s.callId,
      engine: engine,
      retryInterval: _peerRetryInterval,
      connectTimeout: _peerConnectTimeout,
      send: (signal) => _transport.sendToDevice(
        conversationId: s.conversationId,
        toDeviceId: peer.deviceId,
        signal: signal,
      ),
      onState: (state) => _onPeerState(peer.deviceId, state),
    );
    _links[peer.deviceId] = link;
    _participants[peer.deviceId] = GroupCallParticipant(
      deviceId: peer.deviceId,
      accountId: peer.accountId,
      username: peer.username,
    );
    _publishParticipants();
    _aloneTimer?.cancel();
    if (greet) {
      _detached(() => _transport.sendToDevice(
            conversationId: s.conversationId,
            toDeviceId: peer.deviceId,
            signal: CallSignal.accept(
                callId: s.callId, fromDeviceId: selfId),
          ));
    }
    unawaited(link.begin());
    return link;
  }

  Future<void> _dropLink(String deviceId) async {
    final link = _links.remove(deviceId);
    _participants.remove(deviceId);
    await link?.dispose();
    if (_session?.isLive == true) {
      _publishParticipants();
      _armAloneTimer();
    }
  }

  void _onPeerState(String deviceId, GroupCallPeerState state) {
    final p = _participants[deviceId];
    final s = _session;
    if (p == null || s == null || !s.isLive) return;
    final alreadyFailed = p.state == GroupCallPeerState.failed;
    _participants[deviceId] = p.copyWith(state: state);
    if (state == GroupCallPeerState.failed && !alreadyFailed) {
      final failedLink = _links[deviceId];
      if (failedLink != null) unawaited(_recoverFailedLink(deviceId, failedLink));
    }
    if (state == GroupCallPeerState.connected) _peerRelinks.remove(deviceId);
    final firstConnect = state == GroupCallPeerState.connected &&
        s.connectedAt == null;
    _publishParticipants(connectedAt: firstConnect ? _now() : null);
  }

  /// A peer link failed for good (its own bounded retries/ICE restarts are
  /// spent). Rebuild it from scratch a bounded number of times; after that give
  /// the peer up and drop it, so a dead peer neither lingers as a failed tile
  /// forever nor keeps an otherwise-empty call alive (the alone timer then ends
  /// a call with nobody left to talk to).
  Future<void> _recoverFailedLink(
      String deviceId, GroupCallPeerLink failed) async {
    await Future<void>.delayed(_peerRelinkDelay);
    final s = _session;
    if (s == null || s.status != GroupCallStatus.active) return;
    if (!identical(_links[deviceId], failed)) return; // already replaced/left
    final attempts = _peerRelinks[deviceId] ?? 0;
    final member = _memberDevice(s.conversationId, deviceId);
    if (attempts >= _maxPeerRelinks ||
        member == null ||
        !_present.contains(deviceId)) {
      _peerRelinks.remove(deviceId);
      _present.remove(deviceId);
      await _dropLink(deviceId);
      return;
    }
    _peerRelinks[deviceId] = attempts + 1;
    await _dropLink(deviceId);
    if (_session?.callId != s.callId) return;
    await _linkTo(member, greet: true);
  }

  void _publishParticipants({DateTime? connectedAt}) {
    final s = _session;
    if (s == null || !s.isLive) return;
    _session = s.copyWith(
      participants: _participants.values.toList(growable: false),
      connectedAt: connectedAt,
    );
    notifyListeners();
  }

  /// If everyone else has left, don't sit in an empty call forever.
  void _armAloneTimer() {
    _aloneTimer?.cancel();
    _aloneTimer = null;
    final s = _session;
    if (s == null || s.status != GroupCallStatus.active) return;
    if (_present.isNotEmpty || _links.isNotEmpty) return;
    _aloneTimer = Timer(_aloneTimeout, () {
      if (_session?.status == GroupCallStatus.active &&
          _present.isEmpty &&
          _links.isEmpty) {
        unawaited(hangup());
      }
    });
  }

  // ── Engine glue ───────────────────────────────────────────────────────────

  Future<bool> _startEngine(String callId) async {
    final started = Completer<void>();
    _engineStarted = started;
    final engine = _engineFactory();
    _engine = engine;
    _iceSub = engine.localIceCandidates.listen((e) {
      _links[e.peerId]?.onLocalIce(e.candidate);
    });
    _connSub = engine.peerConnectionState.listen((e) {
      _links[e.peerId]?.onConnectionState(e.state);
    });
    try {
      await engine.start();
    } catch (error) {
      // ignore: avoid_print
      print('NANBCALL group media startup failed: $error');
      started.complete();
      if (_session?.callId == callId) await _end(CallEndReason.failed);
      return false;
    }
    started.complete();
    return _session?.callId == callId && (_session?.isLive ?? false);
  }

  // ── Teardown ──────────────────────────────────────────────────────────────

  void _rememberStopped(String callId) {
    if (callId.isEmpty || _stoppedCallIds.contains(callId)) return;
    _stoppedCallIds.add(callId);
    if (_stoppedCallIds.length > 20) _stoppedCallIds.removeAt(0);
  }

  void _detached(Future<void> Function() send) {
    unawaited(() async {
      try {
        await send();
      } catch (_) {/* best-effort */}
    }());
  }

  Future<void> _end(CallEndReason reason) async {
    final s = _session;
    if (s == null || !s.isLive) return;
    _ringTimer?.cancel();
    _ringTimer = null;
    _aloneTimer?.cancel();
    _aloneTimer = null;
    await _iceSub?.cancel();
    _iceSub = null;
    await _connSub?.cancel();
    _connSub = null;
    final links = _links.values.toList();
    _links.clear();
    _participants.clear();
    _present.clear();
    _peerRelinks.clear();
    final engine = _engine;
    _engine = null;
    final effective = (s.status == GroupCallStatus.incomingRinging &&
            (reason == CallEndReason.cancelled ||
                reason == CallEndReason.hangup))
        ? CallEndReason.missed
        : reason;
    final ended = s.copyWith(
      status: GroupCallStatus.ended,
      endReason: effective,
      participants: const [],
    );
    _session = ended;
    notifyListeners();
    for (final l in links) {
      await l.dispose();
    }
    try {
      await engine?.close();
    } catch (_) {/* best-effort */}
    _onCallEnded?.call(ended);
  }

  @override
  void dispose() {
    _ringTimer?.cancel();
    _aloneTimer?.cancel();
    _iceSub?.cancel();
    _connSub?.cancel();
    for (final l in _links.values) {
      unawaited(l.dispose());
    }
    _engine?.close();
    super.dispose();
  }
}
