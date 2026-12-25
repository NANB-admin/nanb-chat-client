import 'package:flutter/widgets.dart';

/// Makes [MediaQuery.size] describe THIS pane instead of the whole window.
///
/// Widgets inside a pane size themselves as a fraction of `MediaQuery` (message
/// bubbles use 78% of the width). In the two-pane web layout the window is
/// much wider than the chat pane, so without this a long message grows past the
/// pane edge and is clipped. Only [MediaQuery.size] changes; padding, insets and
/// everything else pass through. Unbounded constraints leave it untouched.
class PaneMediaQuery extends StatelessWidget {
  const PaneMediaQuery({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
          return child;
        }
        final data = MediaQuery.of(context);
        return MediaQuery(
          data: data.copyWith(
            size: Size(constraints.maxWidth, constraints.maxHeight),
          ),
          child: child,
        );
      },
    );
  }
}
