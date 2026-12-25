import 'package:flutter/material.dart';

import '../design_tokens.dart';

/// Draggable vertical divider between the two panes. Reports horizontal drag
/// deltas; the owner decides how to clamp them.
///
/// At rest it is a single quiet hairline on the app background (so the gutter
/// never shows the page behind it); hovering or dragging brightens it to the
/// accent colour to signal that it can be grabbed.
class ResizeDivider extends StatefulWidget {
  const ResizeDivider({super.key, required this.onDrag});

  final ValueChanged<double> onDrag;

  /// Hit area is wider than the visible line so it is easy to grab.
  static const double hitWidth = 10;

  @override
  State<ResizeDivider> createState() => _ResizeDividerState();
}

class _ResizeDividerState extends State<ResizeDivider> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final active = _hovered || _dragging;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
        onHorizontalDragEnd: (_) => setState(() => _dragging = false),
        onHorizontalDragCancel: () => setState(() => _dragging = false),
        child: Container(
          width: ResizeDivider.hitWidth,
          color: t.bg,
          alignment: Alignment.center,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: active ? 2 : 1,
            color: active ? t.accent : t.border,
          ),
        ),
      ),
    );
  }
}
