import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/message_control.dart';
import 'package:nanb_chat/features/chat/services/history_sync_service.dart';

import 'state_sync_test_host.dart';

class _Harness {
  _Harness({List<String> ids = const [stateConvoId], this.failFor = const {}})
      : host = StateFakeHost(stateConvo()) {
    service = HistorySyncService(
      host,
      conversationIds: () => ids,
      sendSelfControl: (id, body) async {
        if (failFor.contains(id)) throw StateError('not a member');
        sent.add((id, body));
      },
      replayHistoryTo: (id, device) async => replays.add((id, device)),
      now: () => clock,
    );
  }

  final StateFakeHost host;
  final Set<String> failFor;
  late final HistorySyncService service;
  final sent = <(String, String)>[];
  final replays = <(String, String)>[];
  DateTime clock = DateTime.utc(2026, 11, 19, 12);

  Future<void> request({required String from}) async {
    await service.applyInbound(
      conversationId: stateConvoId,
      control: const MessageControl.historyRequest(),
      senderDeviceId: from,
      myDeviceId: stateMyDevice,
    );
    // The replay is scheduled after the conversation lock; let it run.
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('history_request round-trips through encode and decode', () {
    final decoded = MessageControl.tryDecode(
        const MessageControl.historyRequest().encode());

    expect(decoded!.isHistoryRequest, isTrue);
  });

  test('requestAll sends one history_request per chat', () async {
    final h = _Harness(ids: const ['a', 'b']);

    final asked = await h.service.requestAll();

    expect(asked, 2);
    expect(h.sent.map((s) => s.$1), ['a', 'b']);
  });

  test('requestAll still asks the other chats when one cannot be sent',
      () async {
    final h = _Harness(ids: const ['a', 'b'], failFor: const {'a'});

    final asked = await h.service.requestAll();

    expect(asked, 1);
    expect(h.sent.map((s) => s.$1), ['b']);
  });

  test('our other device asks: history is replayed to it', () async {
    final h = _Harness();

    await h.request(from: stateSiblingDevice);

    expect(h.replays, [(stateConvoId, stateSiblingDevice)]);
  });

  test('the peer cannot make us replay our history', () async {
    final h = _Harness();

    await h.request(from: statePeerDevice);

    expect(h.replays, isEmpty);
  });

  test('a request from this very device is ignored', () async {
    final h = _Harness();

    await h.request(from: stateMyDevice);

    expect(h.replays, isEmpty);
  });

  test('a second request inside the cooldown is not replayed again', () async {
    final h = _Harness();

    await h.request(from: stateSiblingDevice);
    await h.request(from: stateSiblingDevice);

    expect(h.replays, hasLength(1));
  });

  test('a request after the cooldown is replayed again', () async {
    final h = _Harness();

    await h.request(from: stateSiblingDevice);
    h.clock = h.clock.add(const Duration(minutes: 3));
    await h.request(from: stateSiblingDevice);

    expect(h.replays, hasLength(2));
  });
}
