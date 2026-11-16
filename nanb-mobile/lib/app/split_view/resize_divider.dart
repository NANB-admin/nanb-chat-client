import 'package:flutter/material.dart';

import '../design_tokens.dart';

/// Draggable vertical divider between the two panes. Reports horizontal drag
/// deltas; the owner decides how to clamp them.
class ResizeDivider extends StatelessWidget {
  const ResizeDivider({super.key, required this.onDrag});

  final ValueChanged<double> onDrag;

  /// Hit area is wider than the visible 1px line so it is easy to grab.
  static const double hitWidth = 10;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: (d) => onDrag(d.delta.dx),
        child: SizedBox(
          width: hitWidth,
          child: Center(child: Container(width: 1, color: t.border)),
        ),
      ),
    );
  }
}
