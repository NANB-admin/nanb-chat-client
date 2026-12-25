import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/web_font_fallback.dart';
import 'delivery_tick.dart';
import 'message_bubble.dart';

/// A message's time, followed by the delivery tick on my own messages.
class BubbleStamp extends StatelessWidget {
  const BubbleStamp({
    super.key,
    required this.time,
    required this.mine,
    this.status,
  });

  final String time;
  final bool mine;
  final BubbleStatus? status;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final color = mine ? t.bubbleOutMuted : t.textMuted;
    final tick = mine ? status : null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          time,
          style: TextStyle(
            fontSize: 11,
            height: 14 / 11,
            color: color,
            fontFamilyFallback: webFontFallback(),
          ),
        ),
        if (tick != null) ...[
          const SizedBox(width: 4),
          DeliveryTick(status: tick, mutedColor: color, readColor: t.accent),
        ],
      ],
    );
  }
}
