import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'call_media_engine.dart';
import 'group_call_media_engine.dart';
import 'models/call_ice_config.dart';

/// Production [GroupCallMediaEngine] on `flutter_webrtc`: ONE microphone capture
/// feeding a relay-only peer connection per remote participant (a full mesh).
/// Same privacy posture as the 1:1 engine — `iceTransportPolicy: relay` against
/// NANb's own TURN, failing CLOSED when no TURN servers are available.
class WebrtcGroupCallMediaEngine implements GroupCallMediaEngine {
  WebrtcGroupCallMediaEngine({
    CallIceConfig config = const CallIceConfig(),
    Future<CallIceConfig> Function()? iceConfigLoader,
  })  : _config = config,
        _iceConfigLoader = iceConfigLoader;

  CallIceConfig _config;
  final Future<CallIceConfig> Function()? _iceConfigLoader;

  MediaStream? _localStream;
  bool _closed = false;
  final Map<String, RTCPeerConnection> _pcs = {};

  /// Browsers play a remote stream only through a media element; one hidden
  /// renderer per peer carries that audio on web. Phones play it natively.
  final Map<String, RTCVideoRenderer> _renderers = {};

  final _ice = StreamController<GroupPeerIceCandidate>.broadcast();
  final _conn = StreamController<GroupPeerConnectionState>.broadcast();

  @override
  Stream<GroupPeerIceCandidate> get localIceCandidates => _ice.stream;

  @override
  Stream<GroupPeerConnectionState> get peerConnectionState => _conn.stream;

  Map<String, dynamic> get _rtcConfig => {
        'iceServers': _config.iceServers,
        if (_config.relayOnly) 'iceTransportPolicy': 'relay',
        'sdpSemantics': 'unified-plan',
        'bundlePolicy': 'max-bundle',
        'rtcpMuxPolicy': 'require',
        'iceCandidatePoolSize': 1,
      };

  @override
  Future<void> start() async {
    final loader = _iceConfigLoader;
    if (loader != null) {
      try {
        _config = await loader();
      } catch (_) {/* handled by the no-servers guard below */}
    }
    if (_config.relayOnly && _config.iceServers.isEmpty) {
      throw StateError('group call: no TURN servers available (relay-only)');
    }
    _localStream = await navigator.mediaDevices
        .getUserMedia({'audio': true, 'video': false});
  }

  @override
  Future<void> addPeer(String peerId) async {
    if (_closed || _pcs.containsKey(peerId)) return;
    final stream = _localStream;
    if (stream == null) throw StateError('group call: engine not started');
    if (kIsWeb) {
      final r = RTCVideoRenderer();
      await r.initialize();
      _renderers[peerId] = r;
    }
    final pc = await createPeerConnection(_rtcConfig);
    if (_closed) {
      await pc.close();
      return;
    }
    _pcs[peerId] = pc;
    for (final track in stream.getTracks()) {
      await pc.addTrack(track, stream);
    }
    pc.onTrack = (RTCTrackEvent event) {
      if (_closed || !kIsWeb || event.streams.isEmpty) return;
      _renderers[peerId]?.srcObject = event.streams.first;
    };
    pc.onIceCandidate = (RTCIceCandidate c) {
      if (_closed || c.candidate == null || _ice.isClosed) return;
      _ice.add((
        peerId: peerId,
        candidate: {
          'candidate': c.candidate,
          'sdpMid': c.sdpMid,
          'sdpMLineIndex': c.sdpMLineIndex,
        },
      ));
    };
    pc.onConnectionState = (RTCPeerConnectionState s) {
      if (_closed || _conn.isClosed) return;
      _conn.add((peerId: peerId, state: _mapState(s)));
    };
  }

  @override
  Future<void> removePeer(String peerId) async {
    final r = _renderers.remove(peerId);
    try {
      r?.srcObject = null;
      await r?.dispose();
    } catch (_) {/* best-effort */}
    final pc = _pcs.remove(peerId);
    try {
      await pc?.close();
    } catch (_) {/* best-effort */}
  }

  RTCPeerConnection _pc(String peerId) {
    final pc = _pcs[peerId];
    if (pc == null) throw StateError('group call: unknown peer $peerId');
    return pc;
  }

  @override
  Future<String> createOffer(String peerId) async {
    final pc = _pc(peerId);
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    return offer.sdp!;
  }

  @override
  Future<String> createAnswer(String peerId, String remoteOffer) async {
    final pc = _pc(peerId);
    await pc.setRemoteDescription(RTCSessionDescription(remoteOffer, 'offer'));
    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    return answer.sdp!;
  }

  @override
  Future<void> acceptAnswer(String peerId, String remoteAnswer) =>
      _pc(peerId)
          .setRemoteDescription(RTCSessionDescription(remoteAnswer, 'answer'));

  @override
  Future<String> restartIce(String peerId) async {
    final pc = _pc(peerId);
    await pc.restartIce();
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    return offer.sdp!;
  }

  @override
  Future<void> addRemoteIce(
      String peerId, Map<String, dynamic> candidate) async {
    await _pcs[peerId]?.addCandidate(RTCIceCandidate(
      candidate['candidate'] as String?,
      candidate['sdpMid'] as String?,
      candidate['sdpMLineIndex'] as int?,
    ));
  }

  @override
  Future<void> setMicMuted(bool muted) async {
    for (final t in _localStream?.getAudioTracks() ?? const []) {
      t.enabled = !muted;
    }
  }

  @override
  Future<void> setSpeakerOn(bool on) async {
    await Helper.setSpeakerphoneOn(on);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final id in _pcs.keys.toList()) {
      await removePeer(id);
    }
    for (final id in _renderers.keys.toList()) {
      await removePeer(id);
    }
    try {
      for (final t in _localStream?.getTracks() ?? const []) {
        await t.stop();
      }
      await _localStream?.dispose();
    } catch (_) {/* best-effort */}
    _localStream = null;
    if (!_ice.isClosed) await _ice.close();
    if (!_conn.isClosed) await _conn.close();
  }

  CallConnectionState _mapState(RTCPeerConnectionState s) {
    switch (s) {
      case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
        return CallConnectionState.connected;
      case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        return CallConnectionState.failed;
      case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
        return CallConnectionState.closed;
      case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
      case RTCPeerConnectionState.RTCPeerConnectionStateConnecting:
      case RTCPeerConnectionState.RTCPeerConnectionStateNew:
        return CallConnectionState.connecting;
    }
  }
}
