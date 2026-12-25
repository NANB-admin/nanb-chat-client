import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/network/ws_liveness_monitor.dart';

void main() {
  late int checks;
  late WsLivenessMonitor monitor;

  setUp(() {
    checks = 0;
    monitor = WsLivenessMonitor(verify: () async => checks++);
  });

  testWidgets('checks the socket on every interval', (tester) async {
    monitor.start();

    await tester.pump(monitor.interval * 3);

    expect(checks, 3);
    monitor.dispose();
  });

  test('checks at once when the tab comes back', () {
    monitor.start();

    monitor.onVisible();

    expect(checks, 1);
    monitor.dispose();
  });

  testWidgets('stops checking once disposed', (tester) async {
    monitor.start();
    monitor.dispose();

    await tester.pump(monitor.interval);

    expect(checks, 0);
  });
}
