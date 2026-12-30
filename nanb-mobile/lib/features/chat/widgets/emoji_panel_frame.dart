import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';

/// The composer panel's sized box. Keyboard-high by default; while one of the
/// [tallTabs] (stickers, GIFs, search) is selected it grows so more than a single row of
/// results is visible, without pushing the composer off screen.
class EmojiPanelFrame extends StatelessWidget {
  const EmojiPanelFrame({
    super.key,
    required this.height,
    required this.tallTabs,
    required this.keyboardInset,
    required this.child,
  });

  final double height;
  final Set<int> tallTabs;

  /// Height of the open soft keyboard. Passed in by the host because a
  /// Scaffold body no longer sees it in its own MediaQuery.
  final double keyboardInset;
  final Widget child;

  static const _screenShare = 0.6;

  /// Room kept above the panel for the app bar and composer.
  static const _reservedAbove = 220.0;
  static const _minHeight = 200.0;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final screen = MediaQuery.sizeOf(context).height;
    final tabs = DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: tabs,
      builder: (context, child) {
        var size = height;
        if (tallTabs.contains(tabs.index)) {
          final room = screen - keyboardInset - _reservedAbove;
          final tall = max(min(screen * _screenShare, room), _minHeight);
          size = keyboardInset > 0 ? tall : max(height, tall);
        }
        return SizedBox(
          height: size,
          child: Material(
            color: t.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
