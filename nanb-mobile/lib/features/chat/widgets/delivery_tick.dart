import 'package:flutter/material.dart';

import '../../../app/widgets/app_icon.dart';
import 'message_bubble.dart';

/// The mark for how far one of my messages has got: clock, sent, delivered or
/// read.
class DeliveryTick extends StatelessWidget {
  const DeliveryTick({
    super.key,
    required this.status,
    required this.mutedColor,
    required this.readColor,
    this.size = 16,
  });

  final BubbleStatus status;
  final Color mutedColor;
  final Color readColor;
  final double size;

  @override
  Widget build(BuildContext context) => switch (status) {
        BubbleStatus.pending =>
          Icon(Icons.schedule, size: size - 3, color: mutedColor),
        BubbleStatus.sent =>
          AppIcon('tick_sent', size: size, color: mutedColor),
        BubbleStatus.delivered =>
          AppIcon('tick_delivered', size: size, color: mutedColor),
        BubbleStatus.read => AppIcon('tick_read', size: size, color: readColor),
      };
}
