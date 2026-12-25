import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/push/push_kind.dart';
import 'package:nanb_chat/features/calls/group_call_controller.dart';
import 'package:nanb_chat/features/calls/models/call_signal.dart';
import 'package:nanb_chat/features/calls/models/group_call_participant.dart';
import 'package:nanb_chat/features/calls/models/group_call_session.dart';

import 'support/group_call_fakes.dart';

class _Rig {
  _Rig(String name, String device,
      {bool callable = true, bool Function()? otherBusy, GroupCallBus? bus}) {
    transport = RecordingGroupTransport(bus: bus, selfDevice: device);
    controller = GroupCallController(
      engineFactory: () => engine = FakeGroupEngine(),
      transport: transport,
      canCall: (_) => callable,
      membersOf: (_) => trio,
      groupName: (_) => 'Trio',
      selfDeviceId: () => device,
      selfAccountId: () => 'acct-$name',
      generateCallId: () => 'call-1',
      otherCallBusy: otherBusy,
      onCallEnded: ended.add,
    );
    bus?.controllers[device] = controller;
  }

  late final RecordingGroupTransport transport;
  late final GroupCallController controller;
  late FakeGroupEngine engine;
  final List<GroupCallSession> ended = [];
}

CallSignal _invite({String callId = 'call-1', String from = 'a1'}) =>
    CallSignal.invite(
        callId: callId,
        mediaKind: CallMediaKind.audio,
        fromDeviceId: from,
        group: true);

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  group('placing a call', () {
    test('rings every member with a group invite and waits for a joiner',
        () async {
      final r = _Rig('alice', 'a1');
      await r.controller.placeCall(conversationId: groupId);
      final invite = r.transport.ofType(CallSignalType.invite).single;
      expect(invite.group, isTrue);
      expect(r.controller.current!.status, GroupCallStatus.outgoingRinging);
    });

    test('does nothing when the group is not callable', () async {
      final r = _Rig('alice', 'a1', callable: false);
      await r.controller.placeCall(conversationId: groupId);
      expect(r.controller.current, isNull);
    });

    test('does nothing while a 1:1 call is live', () async {
      final r = _Rig('alice', 'a1', otherBusy: () => true);
      await r.controller.placeCall(conversationId: groupId);
      expect(r.controller.current, isNull);
    });

    test('ends as failed when the microphone cannot start', () async {
      final r = _Rig('alice', 'a1');
      final failing = GroupCallController(
        engineFactory: () => FakeGroupEngine()..failStart = true,
        transport: r.transport,
        canCall: (_) => true,
        membersOf: (_) => trio,
        groupName: (_) => 'Trio',
        selfDeviceId: () => 'a1',
        selfAccountId: () => 'acct-alice',
        generateCallId: () => 'call-1',
      );
      await failing.placeCall(conversationId: groupId);
      expect(failing.current!.endReason, CallEndReason.failed);
      expect(r.transport.ofType(CallSignalType.invite), isEmpty);
    });

    test('ends as failed when the ring cannot be sent', () async {
      final r = _Rig('alice', 'a1');
      r.transport.failInvite = true;
      await r.controller.placeCall(conversationId: groupId);
      expect(r.controller.current!.endReason, CallEndReason.failed);
    });

    test('first joiner turns the ringing call active and gets a hello',
        () async {
      final r = _Rig('alice', 'a1');
      await r.controller.placeCall(conversationId: groupId);
      await r.controller.handleSignal(
          CallSignal.accept(callId: 'call-1', fromDeviceId: 'b1'),
          fromDeviceId: 'b1',
          conversationId: groupId);
      await _settle();
      expect(r.controller.current!.status, GroupCallStatus.active);
      expect(r.controller.current!.participants.single.username, 'bob');
      final hello = r.transport.sent.where(
          (s) => s.$1 == 'device' && s.$4.type == CallSignalType.accept);
      expect(hello.single.$2, 'b1');
    });
  });

  group('hanging up', () {
    test('before anyone joined cancels with a wake-up push', () async {
      final r = _Rig('alice', 'a1');
      await r.controller.placeCall(conversationId: groupId);
      await r.controller.hangup();
      await _settle();
      final cancel = r.transport.sent
          .where((s) => s.$4.type == CallSignalType.cancel)
          .single;
      expect(cancel.$3, PushKind.callCancel);
    });

    test('after joining broadcasts a silent hangup', () async {
      final r = _Rig('alice', 'a1');
      await r.controller.placeCall(conversationId: groupId);
      await r.controller.handleSignal(
          CallSignal.accept(callId: 'call-1', fromDeviceId: 'b1'),
          fromDeviceId: 'b1',
          conversationId: groupId);
      await r.controller.hangup();
      await _settle();
      final bye = r.transport.sent
          .where((s) => s.$4.type == CallSignalType.hangup)
          .single;
      expect(bye.$3, isNull);
      expect(r.engine.closed, isTrue);
    });
  });

  group('receiving a call', () {
    test('a group invite from a member rings', () async {
      final r = _Rig('bob', 'b1');
      await r.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      final s = r.controller.current!;
      expect(s.status, GroupCallStatus.incomingRinging);
      expect(s.callerName, 'alice');
    });

    test('an invite from a non-member device is ignored', () async {
      final r = _Rig('bob', 'b1');
      await r.controller.handleSignal(_invite(from: 'zz'),
          fromDeviceId: 'zz', conversationId: groupId);
      expect(r.controller.current, isNull);
    });

    test('an invite without the group flag is ignored', () async {
      final r = _Rig('bob', 'b1');
      await r.controller.handleSignal(
          CallSignal.invite(
              callId: 'call-1',
              mediaKind: CallMediaKind.audio,
              fromDeviceId: 'a1'),
          fromDeviceId: 'a1',
          conversationId: groupId);
      expect(r.controller.current, isNull);
    });

    test('an invite from my own other device never rings me', () async {
      final r = _Rig('alice', 'a1');
      await r.controller.handleSignal(_invite(from: 'a2'),
          fromDeviceId: 'a2', conversationId: groupId);
      expect(r.controller.current, isNull);
    });

    test('an invite while busy with another call is ignored', () async {
      final r = _Rig('bob', 'b1', otherBusy: () => true);
      await r.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      expect(r.controller.current, isNull);
    });

    test('a re-delivered invite does not restart the ring', () async {
      final r = _Rig('bob', 'b1');
      await r.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      final first = r.controller.current;
      await r.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      expect(r.controller.current, same(first));
    });

    test('declining signals nothing and ends as declined', () async {
      final r = _Rig('bob', 'b1');
      await r.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      await r.controller.decline();
      expect(r.transport.sent, isEmpty);
      expect(r.controller.current!.endReason, CallEndReason.declined);
    });

    test('a declined call is not re-rung by a late duplicate invite', () async {
      final r = _Rig('bob', 'b1');
      await r.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      await r.controller.decline();
      r.controller.dismiss();
      await r.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      expect(r.controller.current, isNull);
    });

    test('the caller leaving before anyone answered ends the ring as missed',
        () async {
      final r = _Rig('bob', 'b1');
      await r.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      await r.controller.handleSignal(CallSignal.cancel('call-1'),
          fromDeviceId: 'a1', conversationId: groupId);
      expect(r.controller.current!.endReason, CallEndReason.missed);
    });

    test('my other device joining stops the ring without a missed call',
        () async {
      final r = _Rig('bob', 'b1');
      await r.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      await r.controller.handleSignal(
          CallSignal.accept(callId: 'call-1', fromDeviceId: 'b2'),
          fromDeviceId: 'b2',
          conversationId: groupId);
      expect(r.controller.current!.endReason, CallEndReason.answeredElsewhere);
    });

    test('an unanswered ring times out as missed', () async {
      final r = _Rig('bob', 'b1');
      final c = GroupCallController(
        engineFactory: () => FakeGroupEngine(),
        transport: r.transport,
        canCall: (_) => true,
        membersOf: (_) => trio,
        groupName: (_) => 'Trio',
        selfDeviceId: () => 'b1',
        selfAccountId: () => 'acct-bob',
        generateCallId: () => 'x',
        incomingRingTimeout: const Duration(milliseconds: 30),
      );
      await c.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(c.current!.endReason, CallEndReason.missed);
    });
  });

  group('joining', () {
    test('accepting broadcasts a join and opens a link to the caller',
        () async {
      final r = _Rig('bob', 'b1');
      await r.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      await r.controller.accept();
      await _settle();
      expect(r.controller.current!.status, GroupCallStatus.active);
      expect(r.transport.ofType(CallSignalType.accept), isNotEmpty);
      expect(r.engine.peers, ['a1']);
    });

    test('the lower device id offers; the higher one waits', () async {
      final bob = _Rig('bob', 'b1');
      await bob.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      await bob.controller.accept();
      await _settle();
      // bob (b1) > alice (a1): bob must NOT offer.
      expect(bob.transport.ofType(CallSignalType.offer), isEmpty);

      final carol = _Rig('carol', 'c1');
      await carol.controller.handleSignal(_invite(from: 'b1'),
          fromDeviceId: 'b1', conversationId: groupId);
      await carol.controller.accept();
      await _settle();
      expect(carol.transport.ofType(CallSignalType.offer), isEmpty);
    });

    test('the lower device id sends the offer to the higher one', () async {
      final alice = _Rig('alice', 'a1');
      await alice.controller.placeCall(conversationId: groupId);
      await alice.controller.handleSignal(
          CallSignal.accept(callId: 'call-1', fromDeviceId: 'b1'),
          fromDeviceId: 'b1',
          conversationId: groupId);
      await _settle();
      final offer = alice.transport.sent
          .where((s) => s.$4.type == CallSignalType.offer)
          .single;
      expect(offer.$2, 'b1');
    });

    test('an offer for a peer we have not met yet still gets answered',
        () async {
      final bob = _Rig('bob', 'b1');
      // Bob joins via carol's ring; alice (a1 < b1, so she is the offerer)
      // offers before her own join announcement has reached him.
      await bob.controller.handleSignal(_invite(from: 'c1'),
          fromDeviceId: 'c1', conversationId: groupId);
      await bob.controller.accept();
      await bob.controller.handleSignal(
          CallSignal.offer(callId: 'call-1', sdp: 'o', seq: 1),
          fromDeviceId: 'a1',
          conversationId: groupId);
      await _settle();
      final answer = bob.transport.sent
          .where((s) => s.$4.type == CallSignalType.answer)
          .single;
      expect(answer.$2, 'a1');
    });

    test('a duplicate offer re-sends the cached answer, not a new one',
        () async {
      final bob = _Rig('bob', 'b1');
      await bob.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      await bob.controller.accept();
      final offer = CallSignal.offer(callId: 'call-1', sdp: 'o', seq: 1);
      await bob.controller.handleSignal(offer,
          fromDeviceId: 'a1', conversationId: groupId);
      await bob.controller.handleSignal(offer,
          fromDeviceId: 'a1', conversationId: groupId);
      await _settle();
      final answers = bob.transport.ofType(CallSignalType.answer).toList();
      expect(answers.length, 2);
      expect(answers[0].sdp, answers[1].sdp);
    });

    test('signals for another call id are ignored', () async {
      final bob = _Rig('bob', 'b1');
      await bob.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      await bob.controller.accept();
      await bob.controller.handleSignal(
          CallSignal.offer(callId: 'other', sdp: 'o', seq: 1),
          fromDeviceId: 'c1',
          conversationId: groupId);
      await _settle();
      expect(bob.transport.ofType(CallSignalType.answer), isEmpty);
    });

    test('a peer leaving removes it from the roster', () async {
      final alice = _Rig('alice', 'a1');
      await alice.controller.placeCall(conversationId: groupId);
      await alice.controller.handleSignal(
          CallSignal.accept(callId: 'call-1', fromDeviceId: 'b1'),
          fromDeviceId: 'b1',
          conversationId: groupId);
      await alice.controller.handleSignal(CallSignal.hangup('call-1'),
          fromDeviceId: 'b1', conversationId: groupId);
      expect(alice.controller.current!.participants, isEmpty);
      expect(alice.engine.removed, contains('b1'));
    });

    test('a connected peer link is reflected in the roster', () async {
      final alice = _Rig('alice', 'a1');
      await alice.controller.placeCall(conversationId: groupId);
      await alice.controller.handleSignal(
          CallSignal.accept(callId: 'call-1', fromDeviceId: 'b1'),
          fromDeviceId: 'b1',
          conversationId: groupId);
      await _settle();
      await alice.controller.handleSignal(
          CallSignal.answer(callId: 'call-1', sdp: 'a', seq: 1),
          fromDeviceId: 'b1',
          conversationId: groupId);
      await _settle();
      expect(alice.controller.current!.participants.single.state,
          GroupCallPeerState.connected);
      expect(alice.controller.current!.connectedAt, isNotNull);
    });

    test('muting reaches the engine', () async {
      final bob = _Rig('bob', 'b1');
      await bob.controller.handleSignal(_invite(),
          fromDeviceId: 'a1', conversationId: groupId);
      await bob.controller.accept();
      await bob.controller.setMicMuted(true);
      expect(bob.engine.micMuted, isTrue);
      expect(bob.controller.current!.micMuted, isTrue);
    });
  });

  group('three-party mesh over an in-memory bus', () {
    test('everyone ends up connected to everyone', () async {
      final bus = GroupCallBus();
      final alice = _Rig('alice', 'a1', bus: bus);
      final bob = _Rig('bob', 'b1', bus: bus);
      final carol = _Rig('carol', 'c1', bus: bus);

      await alice.controller.placeCall(conversationId: groupId);
      await _settle();
      expect(bob.controller.current!.status, GroupCallStatus.incomingRinging);
      expect(carol.controller.current!.status, GroupCallStatus.incomingRinging);

      await bob.controller.accept();
      await _settle();
      await carol.controller.accept();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      for (final r in [alice, bob, carol]) {
        final s = r.controller.current!;
        expect(s.status, GroupCallStatus.active);
        expect(s.participants.length, 2, reason: 'sees the two others');
        expect(
            s.participants.every((p) => p.state == GroupCallPeerState.connected),
            isTrue,
            reason: '${s.participants}');
      }
    });

    test('when the caller hangs up the others stay connected to each other',
        () async {
      final bus = GroupCallBus();
      final alice = _Rig('alice', 'a1', bus: bus);
      final bob = _Rig('bob', 'b1', bus: bus);
      final carol = _Rig('carol', 'c1', bus: bus);
      await alice.controller.placeCall(conversationId: groupId);
      await _settle();
      await bob.controller.accept();
      await carol.controller.accept();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      await alice.controller.hangup();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(bob.controller.current!.status, GroupCallStatus.active);
      expect(bob.controller.current!.participants.single.username, 'carol');
      expect(carol.controller.current!.participants.single.username, 'bob');
    });

    test('a member who joins late is wired to everyone already in', () async {
      final bus = GroupCallBus();
      final alice = _Rig('alice', 'a1', bus: bus);
      final bob = _Rig('bob', 'b1', bus: bus);
      final carol = _Rig('carol', 'c1', bus: bus);
      await alice.controller.placeCall(conversationId: groupId);
      await _settle();
      await bob.controller.accept();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await carol.controller.accept();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(carol.controller.current!.participants.length, 2);
      expect(alice.controller.current!.participants.length, 2);
      expect(bob.controller.current!.participants.length, 2);
    });

    test('one member declining leaves the caller ringing out', () async {
      final bus = GroupCallBus();
      final alice = _Rig('alice', 'a1', bus: bus);
      final bob = _Rig('bob', 'b1', bus: bus);
      await alice.controller.placeCall(conversationId: groupId);
      await _settle();
      expect(bob.controller.current!.status, GroupCallStatus.incomingRinging);
      // The same ring declined at bob must not touch alice's call.
      await bob.controller.decline();
      expect(alice.controller.current!.status, GroupCallStatus.outgoingRinging);
    });
  });
}
