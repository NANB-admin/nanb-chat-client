import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/chat_list_connector.dart';

void main() {
  var attempts = 0;
  var failuresLeft = 0;
  var connected = 0;
  late ChatListConnector connector;

  setUp(() {
    attempts = 0;
    failuresLeft = 0;
    connected = 0;
    var loaded = false;
    connector = ChatListConnector(
      connect: () async {
        attempts++;
        if (failuresLeft > 0) {
          failuresLeft--;
          throw StateError('disk');
        }
        loaded = true;
      },
      loaded: () => loaded,
      onConnected: () async => connected++,
      retryWaits: const [Duration(seconds: 1), Duration(seconds: 5)],
    );
  });

  testWidgets('a failed connect is retried', (tester) async {
    failuresLeft = 1;
    await connector.start();

    await tester.pump(const Duration(seconds: 1));

    expect(attempts, 2);
    connector.dispose();
  });

  testWidgets('a failed connect is reported', (tester) async {
    failuresLeft = 1;

    await connector.start();

    expect(connector.failed, isTrue);
    connector.dispose();
  });

  testWidgets('later retries wait longer', (tester) async {
    failuresLeft = 5;
    await connector.start();
    await tester.pump(const Duration(seconds: 1));

    await tester.pump(const Duration(seconds: 4));

    expect(attempts, 2);
    connector.dispose();
  });

  testWidgets('retry() tries again at once', (tester) async {
    failuresLeft = 1;
    await connector.start();

    await connector.retry();

    expect(connector.failed, isFalse);
    connector.dispose();
  });

  testWidgets('the follow-up work runs once connected', (tester) async {
    failuresLeft = 1;
    await connector.start();

    await tester.pump(const Duration(seconds: 1));

    expect(connected, 1);
    connector.dispose();
  });

  testWidgets('a connect that returns without loading counts as failed',
      (tester) async {
    final stuck = ChatListConnector(
      connect: () async {},
      loaded: () => false,
      onConnected: () async {},
    );

    await stuck.start();

    expect(stuck.failed, isTrue);
    stuck.dispose();
    connector.dispose();
  });

  testWidgets('no retry happens after dispose', (tester) async {
    failuresLeft = 1;
    await connector.start();

    connector.dispose();
    await tester.pump(const Duration(seconds: 10));

    expect(attempts, 1);
  });
}
