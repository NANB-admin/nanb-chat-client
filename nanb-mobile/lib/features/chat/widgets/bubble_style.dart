import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Shape and size shared by every message bubble.
abstract final class BubbleStyle {
  static const EdgeInsets padding =
      EdgeInsets.symmetric(horizontal: 14, vertical: 10);
  static const Radius corner = Radius.circular(20);

  /// The sharper corner on the sender's side.
  static const Radius senderCorner = Radius.circular(6);

  /// 289 as designed, less on a very narrow window.
  static double maxWidth(BuildContext context) =>
      math.min(289, MediaQuery.sizeOf(context).width * 0.82);

  static BorderRadius radius({required bool mine, bool tail = true}) =>
      BorderRadius.only(
        topLeft: corner,
        topRight: corner,
        bottomLeft: tail && !mine ? senderCorner : corner,
        bottomRight: tail && mine ? senderCorner : corner,
      );
}
