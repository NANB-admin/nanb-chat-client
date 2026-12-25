import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/calls/group_call_controller.dart';
import 'package:nanb_chat/features/calls/models/call_signal.dart';
import 'package:nanb_chat/features/calls/models/group_call_session.dart';

import 'support/group_call_fakes.dart';

// A peer link that fails for good must be rebuilt a bounded number of times and
// then dropped, instead of sitting as a dead tile forever.

void main() {
  late FakeGroupEngine engine;
  late RecordingGroupTransport transport;
  late GroupCallController controller;

  setUp(() {
    engine = FakeGroupEngine();
    transport = RecordingGroupTransport(selfDevice: 'a1');
    controller = GroupCallController(
      engineFactory: () => engine,
      transport: transport,
      canCall: (_) => true,
      membersOf: (_) => trio,
      groupName: (_) => 'Trio',
      selfDeviceId: () => 'a1',
      selfAccountId: () => 'acct-alice',
      generateCallId: () => 'call-1',
      peerConnectTimeout: const Duration(milliseconds: 30),
      peerRelinkDelay: const Duration(milliseconds: 5),
      aloneTimeout: const Duration(minutes: 5),
    );
  });

  tearDown(() => controller.dispose());

  Future<void> joinedByBobWhoNeverAnswers() async {
    await controller.placeCall(conversationId: groupId);
    await controller.handleSignal(
        CallSignal.accept(callId: 'call-1', fromDeviceId: 'b1'),
        fromDeviceId: 'b1',
        conversationId: groupId);
  }

  test('a failed peer link is rebuilt from scratch', () async {
    await joinedByBobWhoNeverAnswers();
    await Future<void>.delayed(const Duration(milliseconds: 90));

    expect(engine.peers.where((p) => p == 'b1').length, greaterThan(1));
  });

  test('a peer that keeps failing is rebuilt a bounded number of times',
      () async {
    await joinedByBobWhoNeverAnswers();
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(engine.peers.where((p) => p == 'b1').length, 3);
  });

  test('a peer that keeps failing is finally dropped from the call', () async {
    await joinedByBobWhoNeverAnswers();
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(controller.current!.participants, isEmpty);
  });

  test('the call itself stays live while a peer is being retried', () async {
    await joinedByBobWhoNeverAnswers();
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(controller.current!.status, GroupCallStatus.active);
  });
}
