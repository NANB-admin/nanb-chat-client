import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/calls/call_controller.dart';
import 'package:nanb_chat/features/calls/call_media_engine.dart';
import 'package:nanb_chat/features/calls/models/call_session.dart';
import 'package:nanb_chat/features/calls/models/call_signal.dart';

import 'support/recording_call_transport.dart';
import 'support/scripted_call_engine.dart';

// ICE-restart bounds, stale invites, ring-stop ordering, video speaker.

const _convoId = '1to1:me-acc:peer-acc';
const _peerAcc = 'peer-acc';
const _peerDev = 'peer-dev-1';
final _now = DateTime.utc(2026, 6, 14, 12);

void main() {
  late ScriptedCallEngine engine;
  late RecordingCallTransport transport;
  late List<CallSession> ended;
  final controllers = <CallController>[];

  setUp(() {
    engine = ScriptedCallEngine();
    transport = RecordingCallTransport();
    ended = [];
  });

  tearDown(() {
    for (final c in controllers) {
      c.dispose();
    }
    controllers.clear();
  });

  CallController build({
    String callId = 'call-1',
    List<Duration> backoff = const [Duration.zero, Duration.zero],
    Duration giveUp = const Duration(minutes: 5),
  }) {
    final c = CallController(
      engineFactory: () => engine,
      transport: transport,
      canCall: (_) => true,
      selfDeviceId: () => 'my-dev',
      generateCallId: () => callId,
      clock: () => _now,
      onCallEnded: ended.add,
      iceRestartBackoff: backoff,
      iceGiveUpWindow: giveUp,
      connectRetryInterval: const Duration(minutes: 5),
      connectTimeout: const Duration(minutes: 10),
    );
    controllers.add(c);
    return c;
  }

  Future<void> peer(CallController c, CallSignal sig) => c.handleSignal(
        sig,
        fromAccountId: _peerAcc,
        fromDeviceId: _peerDev,
        conversationId: _convoId,
        peerUsername: '@peer',
      );

  CallSignal invite(String callId,
          {int? sentAtMs, CallMediaKind kind = CallMediaKind.audio}) =>
      CallSignal.invite(
        callId: callId,
        mediaKind: kind,
        fromDeviceId: _peerDev,
        sentAtMs: sentAtMs,
      );

  int msAgo(int seconds) =>
      _now.subtract(Duration(seconds: seconds)).millisecondsSinceEpoch;

  Future<void> connectedCaller(CallController c) async {
    await c.placeCall(
      conversationId: _convoId,
      peerAccountId: _peerAcc,
      peerUsername: '@peer',
    );
    await peer(c, CallSignal.accept(callId: 'call-1', fromDeviceId: _peerDev));
    await peer(
        c, CallSignal.answer(callId: 'call-1', sdp: 'ANSWER_SDP', seq: 1));
    engine.emitConn(CallConnectionState.connected);
    await pumpEventQueue();
  }

  group('ICE restart recovery (caller)', () {
    test('a re-offer that cannot be sent does not end the call', () async {
      final c = build(backoff: const [Duration.zero, Duration(minutes: 10)]);
      await connectedCaller(c);
      transport.failTypes.add(CallSignalType.offer);

      engine.emitConn(CallConnectionState.failed);
      await pumpEventQueue();

      expect(c.current!.status, isNot(CallStatus.ended));
    });

    test('the next restart is attempted after a failed re-offer', () async {
      final c = build(backoff: const [Duration.zero, Duration.zero, Duration.zero]);
      await connectedCaller(c);
      transport.failTypes.add(CallSignalType.offer);

      engine.emitConn(CallConnectionState.failed);
      await pumpEventQueue();

      expect(engine.restartIceCalls, 3);
    });

    test('the call ends as failed once every restart attempt is spent',
        () async {
      final c = build(backoff: const [Duration.zero, Duration.zero]);
      await connectedCaller(c);
      transport.failTypes.add(CallSignalType.offer);

      engine.emitConn(CallConnectionState.failed);
      await pumpEventQueue();

      expect(c.current!.endReason, CallEndReason.failed);
    });

    test('a pending backed-off restart does not outlive the hard deadline',
        () async {
      final c = build(
        backoff: const [Duration.zero, Duration(minutes: 10)],
        giveUp: const Duration(milliseconds: 50),
      );
      await connectedCaller(c);
      transport.failTypes.add(CallSignalType.offer);

      engine.emitConn(CallConnectionState.failed);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(c.current!.status, CallStatus.ended);
    });

    test('a successful reconnect cancels the hard deadline', () async {
      final c = build(
        backoff: const [Duration.zero, Duration(minutes: 10)],
        giveUp: const Duration(milliseconds: 50),
      );
      await connectedCaller(c);

      engine.emitConn(CallConnectionState.failed);
      await pumpEventQueue();
      engine.emitConn(CallConnectionState.connected);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(c.current!.status, CallStatus.active);
    });
  });

  group('stale invites', () {
    test('an invite older than the threshold does not ring', () async {
      final c = build();
      await peer(c, invite('call-x', sentAtMs: msAgo(120)));

      expect(c.current, isNull);
    });

    test('an invite older than the threshold is logged as missed', () async {
      final c = build();
      await peer(c, invite('call-x', sentAtMs: msAgo(120)));

      expect(ended.single.endReason, CallEndReason.missed);
    });

    test('a fresh invite rings', () async {
      final c = build();
      await peer(c, invite('call-x', sentAtMs: msAgo(10)));

      expect(c.current!.status, CallStatus.incomingRinging);
    });

    test('an invite without a send time (older build) rings', () async {
      final c = build();
      await peer(c, invite('call-x'));

      expect(c.current!.status, CallStatus.incomingRinging);
    });

    test('a stale invite ends a waiting push placeholder as missed', () async {
      final c = build();
      c.ringFromPush(conversationId: _convoId, callerName: 'Peer');
      await peer(c, invite('call-x', sentAtMs: msAgo(120)));

      expect(c.current!.endReason, CallEndReason.missed);
    });
  });

  group('answering', () {
    test('the stop-ring for sibling devices is sent after the accept',
        () async {
      final c = build();
      await peer(c, invite('call-1'));
      await c.accept();
      await pumpEventQueue();

      expect(transport.firstIndexOf(CallSignalType.cancel),
          greaterThan(transport.firstIndexOf(CallSignalType.accept)));
    });

    test('an incoming invite does not send a ringing signal', () async {
      final c = build();
      await peer(c, invite('call-1'));
      await pumpEventQueue();

      expect(transport.ofType(CallSignalType.ringing), isEmpty);
    });

    test('a video call turns the speakerphone on by default', () async {
      final c = build();
      await peer(c, invite('call-1', kind: CallMediaKind.video));
      await c.accept();
      await pumpEventQueue();

      expect(c.current!.speakerOn, isTrue);
    });

    test('an audio call leaves the speakerphone off', () async {
      final c = build();
      await peer(c, invite('call-1'));
      await c.accept();
      await pumpEventQueue();

      expect(c.current!.speakerOn, isFalse);
    });
  });
}
