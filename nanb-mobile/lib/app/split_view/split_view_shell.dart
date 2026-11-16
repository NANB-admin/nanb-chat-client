import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../features/chat/chat_list_screen.dart';
import 'resize_divider.dart';
import 'split_view_scope.dart';

/// Wraps the chat list + chat thread routes. On a wide WEB window it shows the
/// chat list on the left and the routed chat on the right, with a draggable
/// divider; otherwise it returns [child] untouched (the original one-pane
/// flow, with a Back button from a thread to the list).
///
/// [enabled] defaults to "running in a browser"; tests pass it explicitly.
class SplitViewShell extends StatefulWidget {
  const SplitViewShell({
    super.key,
    required this.child,
    required this.selectedConversationId,
    bool? enabled,
    this.listPane,
  }) : _enabled = enabled;

  /// The router's current route content (a thread, or the placeholder).
  final Widget child;
  final String? selectedConversationId;
  final bool? _enabled;

  /// Left pane override for tests; defaults to the real [ChatListScreen].
  final Widget? listPane;

  /// Narrowest window that still gets two panes.
  static const double splitBreakpoint = 720;
  static const double minListWidth = 280;
  static const double minDetailWidth = 360;
  static const double defaultListWidth = 360;

  @override
  State<SplitViewShell> createState() => _SplitViewShellState();
}

class _SplitViewShellState extends State<SplitViewShell> {
  double _listWidth = SplitViewShell.defaultListWidth;

  bool get _enabled => widget._enabled ?? kIsWeb;

  double _clamp(double width, double total) {
    final max = total - SplitViewShell.minDetailWidth - ResizeDivider.hitWidth;
    return width.clamp(SplitViewShell.minListWidth, max < SplitViewShell.minListWidth ? SplitViewShell.minListWidth : max);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final split =
            _enabled && constraints.maxWidth >= SplitViewShell.splitBreakpoint;
        final scoped = SplitViewScope(
          isSplit: split,
          selectedConversationId: widget.selectedConversationId,
          child: split ? _buildSplit(constraints.maxWidth) : widget.child,
        );
        return scoped;
      },
    );
  }

  Widget _buildSplit(double total) {
    final listWidth = _clamp(_listWidth, total);
    return Row(
      children: [
        SizedBox(
          width: listWidth,
          child: widget.listPane ?? const ChatListScreen(),
        ),
        ResizeDivider(
          onDrag: (dx) => setState(() => _listWidth = _clamp(listWidth + dx, total)),
        ),
        Expanded(child: widget.child),
      ],
    );
  }
}
