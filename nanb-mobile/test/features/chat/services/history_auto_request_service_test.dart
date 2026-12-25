import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/history_auto_request_service.dart';

class _Harness {
  _Harness({
    this.ids = const ['a', 'b'],
    this.unsendable = const {},
    this.initialDelay = Duration.zero,
  }) {
    service = _build();
  }

  final List<String> ids;
  final Set<String> unsendable;
  final Duration initialDelay;
  final requests = <String>[];
  String? stored;
  DateTime clock = DateTime.utc(2026, 11, 19, 12);
  late HistoryAutoRequestService service;

  HistoryAutoRequestService _build() => HistoryAutoRequestService(
        conversationIds: () => ids,
        requestConversation: (id) async {
          if (unsendable.contains(id)) return false;
          requests.add(id);
          return true;
        },
        load: () async => stored,
        save: (json) async => stored = json,
        initialDelay: initialDelay,
        now: () => clock,
      );

  /// A new process: same stored state, fresh in-memory service.
  void restart() => service = _build();

  void advance(Duration d) => clock = clock.add(d);
}

void main() {
  test('first tick asks for every chat', () async {
    final h = _Harness();

    final sent = await h.service.tick();

    expect(sent, 2);
    expect(h.requests, ['a', 'b']);
  });

  test('does not ask until the initial delay has passed', () async {
    final h = _Harness(initialDelay: const Duration(minutes: 2));

    final early = await h.service.tick();
    h.advance(const Duration(minutes: 3));
    final later = await h.service.tick();

    expect(early, 0);
    expect(later, 2);
  });

  test('a second tick right away asks for nothing', () async {
    final h = _Harness();

    await h.service.tick();
    final sent = await h.service.tick();

    expect(sent, 0);
  });

  test('asks again once the retry interval has passed', () async {
    final h = _Harness();

    await h.service.tick();
    h.advance(const Duration(minutes: 11));
    final sent = await h.service.tick();

    expect(sent, 2);
  });

  test('stops after the maximum number of attempts', () async {
    final h = _Harness(ids: const ['a']);

    for (var i = 0; i < 5; i++) {
      await h.service.tick();
      h.advance(const Duration(minutes: 11));
    }

    expect(h.requests, hasLength(3));
  });

  test('a chat that could not be asked is not counted and is retried',
      () async {
    final h = _Harness(ids: const ['a', 'b'], unsendable: {'a'});

    final first = await h.service.tick();
    h.unsendable.clear();
    final second = await h.service.tick();

    expect(first, 1);
    expect(second, 1);
    expect(h.requests, ['b', 'a']);
  });

  test('stops asking once the window since the first run is over', () async {
    final h = _Harness();

    await h.service.tick();
    h.advance(const Duration(days: 4));
    final sent = await h.service.tick();

    expect(sent, 0);
  });

  test('attempts survive a restart', () async {
    final h = _Harness(ids: const ['a']);

    await h.service.tick();
    h.restart();
    final sent = await h.service.tick();

    expect(sent, 0);
  });

  test('unreadable saved state starts over instead of failing', () async {
    final h = _Harness(ids: const ['a']);
    h.stored = 'not json';
    h.restart();

    final sent = await h.service.tick();

    expect(sent, 1);
  });
}
