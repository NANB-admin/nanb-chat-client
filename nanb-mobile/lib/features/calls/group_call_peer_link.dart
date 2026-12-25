import 'dart:async';

import 'call_media_engine.dart';
import 'group_call_media_engine.dart';
import 'local_ice_outbox.dart';
import 'models/call_signal.dart';
import 'models/group_call_participant.dart';
import 'remote_ice_buffer.dart';

/// The SDP/ICE negotiation with ONE remote participant of a group call — the
/// per-pair counterpart of the 1:1 handshake in `CallController`, with the same
/// reliability tricks (idempotent offer retries, cached answers, candidates
/// that never overtake their SDP, bounded ICE restarts) but scoped to a single
/// link so one bad peer never takes the whole call down.
///
/// Who offers: the pair's roles are fixed by comparing device ids — the LOWER id
/// is the offerer ([isOfferer]) — so two participants that learn of each other
/// at the same moment can never both offer (glare).
class GroupCallPeerLink {
  GroupCallPeerLink({
    required this.peerId,
    required this.isOfferer,
    required this.callId,
    required GroupCallMediaEngine engine,
    required Future<void> Function(CallSignal signal) send,
    required void Function(GroupCallPeerState state) onState,
    this.retryInterval = const Duration(seconds: 15),
    this.connectTimeout = const Duration(seconds: 45),
    this.dropWindow = const Duration(seconds: 12),
  })  : _engine = engine,
        _send = send,
        _onState = onState {
    _localIce = LocalIceOutbox(send: _sendIceBatch);
    _remoteIce = RemoteIceBuffer(apply: (c) => _engine.addRemoteIce(peerId, c));
  }

  final String peerId;
  final bool isOfferer;
  final String callId;
  final Duration retryInterval;
  final Duration connectTimeout;
  final Duration dropWindow;

  final GroupCallMediaEngine _engine;
  final Future<void> Function(CallSignal signal) _send;
  final void Function(GroupCallPeerState state) _onState;
  late final LocalIceOutbox _localIce;
  late final RemoteIceBuffer _remoteIce;

  static const int _maxRetries = 3;
  static const int _maxIceRestarts = 2;

  final Completer<void> _ready = Completer<void>();
  bool _disposed = false;
  bool _connected = false;

  int _offerSeq = 0;
  String? _currentOffer;
  bool _answerApplied = false;
  String? _lastRemoteOffer;
  String? _lastAnswer;
  int _retries = 0;
  int _iceRestarts = 0;
  Timer? _retryTimer;
  Timer? _connectTimer;
  Timer? _dropTimer;

  /// Opens the peer connection; the offerer then sends its offer.
  Future<void> begin() async {
    _connectTimer = Timer(connectTimeout, () {
      if (!_connected) _fail();
    });
    try {
      await _engine.addPeer(peerId);
      if (!_ready.isCompleted) _ready.complete();
    } catch (_) {
      if (!_ready.isCompleted) _ready.complete();
      _fail();
      return;
    }
    if (_disposed) return;
    if (isOfferer) await _offer();
  }

  Future<void> _offer() async {
    if (_disposed) return;
    try {
      _localIce.hold();
      final sdp = await _engine.createOffer(peerId);
      if (_disposed) return;
      _offerSeq = 1;
      _currentOffer = sdp;
      _answerApplied = false;
      await _sendCurrentOffer();
      _armRetry();
    } catch (_) {
      _fail();
    }
  }

  Future<bool> _sendCurrentOffer() async {
    final sdp = _currentOffer;
    if (_disposed || sdp == null) return false;
    try {
      await _send(CallSignal.offer(callId: callId, sdp: sdp, seq: _offerSeq));
    } catch (_) {
      return false;
    }
    if (_disposed) return false;
    _localIce.release();
    return true;
  }

  /// The remote's offer (we are the answerer — or a re-offer after an ICE
  /// restart).
  Future<void> onOffer(CallSignal sig) async {
    if (isOfferer || _disposed) return;
    await _ready.future;
    if (_disposed) return;
    final sdp = sig.sdp!;
    if (sdp == _lastRemoteOffer) {
      final cached = _lastAnswer;
      if (cached != null) await _sendAnswer(cached, sig.seq);
      return;
    }
    _lastRemoteOffer = sdp;
    _lastAnswer = null;
    _localIce.hold();
    _remoteIce.hold();
    final String answer;
    try {
      answer = await _engine.createAnswer(peerId, sdp);
    } catch (_) {
      _lastRemoteOffer = null;
      if (!_connected) _fail();
      return;
    }
    if (_disposed) return;
    _lastAnswer = answer;
    await _remoteIce.release();
    await _sendAnswer(answer, sig.seq);
  }

  Future<void> _sendAnswer(String answer, int? seq) async {
    try {
      await _send(CallSignal.answer(callId: callId, sdp: answer, seq: seq));
    } catch (_) {
      return; // the offerer's retry brings us back here
    }
    if (!_disposed) _localIce.release();
  }

  Future<void> onAnswer(CallSignal sig) async {
    if (!isOfferer || _disposed) return;
    await _ready.future;
    if (_disposed) return;
    if (sig.seq != null && sig.seq != _offerSeq) return;
    if (_answerApplied || _currentOffer == null) return;
    _answerApplied = true;
    try {
      await _engine.acceptAnswer(peerId, sig.sdp!);
    } catch (_) {
      _answerApplied = false;
      return;
    }
    if (_disposed) return;
    await _remoteIce.release();
    _armRetry();
  }

  Future<void> onRemoteIce(List<Map<String, dynamic>> candidates) async {
    if (_disposed) return;
    for (final c in candidates) {
      await _remoteIce.add(c);
    }
  }

  void onLocalIce(Map<String, dynamic> candidate) {
    if (_disposed) return;
    _localIce.add(candidate);
  }

  Future<void> _sendIceBatch(List<Map<String, dynamic>> batch) async {
    if (_disposed) return;
    await _send(CallSignal.iceBatch(callId: callId, candidates: batch));
  }

  void onConnectionState(CallConnectionState state) {
    if (_disposed) return;
    switch (state) {
      case CallConnectionState.connected:
        _connected = true;
        _iceRestarts = 0;
        _retryTimer?.cancel();
        _connectTimer?.cancel();
        _dropTimer?.cancel();
        _dropTimer = null;
        _onState(GroupCallPeerState.connected);
      case CallConnectionState.failed:
        _dropTimer?.cancel();
        _dropTimer = null;
        _recover();
      case CallConnectionState.closed:
        break; // we closed it, or the call is ending
      case CallConnectionState.connecting:
        if (_connected) {
          // A transient `disconnected`; if it never returns, treat it as failed.
          _dropTimer ??= Timer(dropWindow, () {
            _dropTimer = null;
            if (!_disposed) _recover();
          });
        }
    }
  }

  /// The media path failed. The offerer re-gathers + re-offers (bounded); the
  /// answerer just waits for that re-offer, and the connect timer gives up.
  void _recover() {
    if (_disposed) return;
    if (isOfferer && _iceRestarts < _maxIceRestarts) {
      _iceRestarts++;
      unawaited(_restart());
      return;
    }
    if (_connected) _fail();
  }

  Future<void> _restart() async {
    try {
      _localIce.hold();
      _remoteIce.hold();
      final sdp = await _engine.restartIce(peerId);
      if (_disposed) return;
      _offerSeq++;
      _currentOffer = sdp;
      _answerApplied = false;
      if (!await _sendCurrentOffer()) throw StateError('re-offer not sent');
      _connected = false;
      _armRetry();
      _connectTimer?.cancel();
      _connectTimer = Timer(connectTimeout, () {
        if (!_connected) _fail();
      });
    } catch (_) {
      _fail();
    }
  }

  void _armRetry() {
    _retryTimer?.cancel();
    if (_disposed || _connected || !isOfferer) return;
    _retryTimer = Timer(retryInterval, () {
      if (_disposed || _connected || _retries >= _maxRetries) return;
      _retries++;
      if (!_answerApplied) {
        unawaited(_sendCurrentOffer());
        _armRetry();
      } else if (_iceRestarts < _maxIceRestarts) {
        _iceRestarts++;
        unawaited(_restart());
      }
    });
  }

  void _fail() {
    if (_disposed) return;
    _onState(GroupCallPeerState.failed);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _retryTimer?.cancel();
    _connectTimer?.cancel();
    _dropTimer?.cancel();
    _localIce.clear();
    _remoteIce.clear();
    try {
      await _engine.removePeer(peerId);
    } catch (_) {/* best-effort */}
  }
}
