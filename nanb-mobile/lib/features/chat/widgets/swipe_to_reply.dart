import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Swipe a message row to the right to reply to it. The row snaps back (it is a
/// reply gesture, not a dismiss), and a light tick tells the user the moment the
/// swipe has gone far enough to count.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({
    super.key,
    required this.swipeKey,
    required this.onReply,
    required this.background,
    required this.child,
  });

  /// Identifies the row to the underlying [Dismissible].
  final Key swipeKey;
  final VoidCallback onReply;
  final Widget background;
  final Widget child;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> {
  static const _threshold = 0.28;

  /// Whether this swipe has already ticked.
  bool _ticked = false;

  void _tick() {
    if (_ticked) return;
    _ticked = true;
    unawaited(HapticFeedback.selectionClick());
  }

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: widget.swipeKey,
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: _threshold},
      onUpdate: (details) {
        if (details.progress == 0) {
          _ticked = false;
        } else if (details.reached && !details.previousReached) {
          _tick();
        }
      },
      confirmDismiss: (_) async {
        // A quick flick replies without ever crossing the threshold.
        _tick();
        widget.onReply();
        return false;
      },
      background: widget.background,
      child: widget.child,
    );
  }
}
