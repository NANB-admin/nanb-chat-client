import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/single_tab_gate.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/core/platform/tab_lock.dart';

class _Lock implements TabLock {
  _Lock({required this.free});

  final bool free;
  int takeOvers = 0;

  @override
  Future<bool> tryAcquire() async => free;

  @override
  Future<void> takeOver() async => takeOvers++;
}

Future<void> _pump(WidgetTester tester, TabLock lock) async {
  await tester.pumpWidget(SingleTabGate(
    lock: lock,
    child: const Text('app', textDirection: TextDirection.ltr),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('runs the app when no other tab has it', (tester) async {
    await _pump(tester, _Lock(free: true));

    expect(find.text('app'), findsOneWidget);
  });

  testWidgets('does not build the app while another tab has it',
      (tester) async {
    await _pump(tester, _Lock(free: false));

    expect(find.text('app'), findsNothing);
  });

  testWidgets('the holding screen uses the app theme', (tester) async {
    await _pump(tester, _Lock(free: false));

    final theme = Theme.of(tester.element(find.text('Use here')));
    expect(theme.colorScheme.primary, buildLightTheme().colorScheme.primary);
  });

  testWidgets('Use here takes the lock over', (tester) async {
    final lock = _Lock(free: false);
    await _pump(tester, lock);

    await tester.tap(find.text('Use here'));
    await tester.pumpAndSettle();

    expect(lock.takeOvers, 1);
  });

  testWidgets('Use here runs the app', (tester) async {
    await _pump(tester, _Lock(free: false));

    await tester.tap(find.text('Use here'));
    await tester.pumpAndSettle();

    expect(find.text('app'), findsOneWidget);
  });
}
