import 'package:flutter/material.dart';

import '../core/platform/tab_lock.dart';
import 'theme.dart';

/// Builds [child] only while this tab holds the [TabLock]. Otherwise nothing of
/// the app is started, and the user can move it here.
class SingleTabGate extends StatefulWidget {
  const SingleTabGate({super.key, required this.lock, required this.child});

  final TabLock lock;
  final Widget child;

  @override
  State<SingleTabGate> createState() => _SingleTabGateState();
}

class _SingleTabGateState extends State<SingleTabGate> {
  /// Null while the lock is being asked for.
  bool? _active;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  Future<void> _ask() async {
    final active = await widget.lock.tryAcquire();
    if (mounted) setState(() => _active = active);
  }

  Future<void> _useHere() async {
    await widget.lock.takeOver();
    if (mounted) setState(() => _active = true);
  }

  @override
  Widget build(BuildContext context) {
    return switch (_active) {
      true => widget.child,
      null => const SizedBox.shrink(),
      false => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildLightTheme(),
          darkTheme: buildDarkTheme(),
          home: Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Chat is open in another tab.'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _useHere,
                    child: const Text('Use here'),
                  ),
                ],
              ),
            ),
          ),
        ),
    };
  }
}
