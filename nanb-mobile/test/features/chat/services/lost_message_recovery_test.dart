import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/lost_message_recovery.dart';

void main() {
  late SecureStorageInMemory storage;
  late List<String> requested;
  late DateTime now;
  late bool sendable;

  setUp(() {
    storage = SecureStorageInMemory();
    requested = [];
    now = DateTime.utc(2026);
    sendable = true;
  });

  LostMessageRecovery run() => LostMessageRecovery(
        storage: storage,
        now: () => now,
        request: (id) async {
          if (sendable) requested.add(id);
          return sendable;
        },
      );

  test('asks for the chat that lost a message', () async {
    await run().add('c');
    await pumpEventQueue();

    expect(requested, ['c']);
  });

  test('a request that could not go is sent by a later run', () async {
    sendable = false;
    await run().add('c');
    await pumpEventQueue();
    sendable = true;

    await run().drain();

    expect(requested, ['c']);
  });

  test('asks a second time after the wait', () async {
    final recovery = run();
    await recovery.add('c');
    await pumpEventQueue();
    now = now.add(recovery.resendAfter);

    await recovery.drain();

    expect(requested, ['c', 'c']);
  });

  test('does not repeat before the wait', () async {
    final recovery = run();
    await recovery.add('c');
    await pumpEventQueue();

    await recovery.drain();

    expect(requested, ['c']);
  });

  test('another loss just after a request does not repeat it at once',
      () async {
    final recovery = run();
    await recovery.add('c');
    await pumpEventQueue();

    await recovery.add('c');
    await pumpEventQueue();

    expect(requested, ['c']);
  });

  test('stops after the second request', () async {
    final recovery = run();
    await recovery.add('c');
    await pumpEventQueue();
    now = now.add(recovery.resendAfter);
    await recovery.drain();
    now = now.add(recovery.resendAfter);

    await recovery.drain();

    expect(requested, hasLength(2));
  });
}
