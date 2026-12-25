import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import 'bubble_style.dart';

/// The quoted message shown with a reply (who + one-line preview).
class ReplyPreview extends StatelessWidget {
  const ReplyPreview({
    super.key,
    required this.who,
    required this.text,
    required this.t,
    this.onTap,
  });
  final String who;
  final String text;
  final DesignTokens t;

  /// Tapping the chip (jump to the quoted message). Null → not tappable.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      constraints: BoxConstraints(maxWidth: BubbleStyle.maxWidth(context)),
      decoration: BoxDecoration(
        color: t.accentContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 2, height: 28, color: t.accent),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  who,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 14 / 11,
                    fontWeight: FontWeight.w600,
                    color: t.accent,
                  ),
                ),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    color: t.accentContainerText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return chip;
    // Opaque so the whole chip (not just its text) is the tap target; a
    // long-press still reaches the bubble's own actions menu.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: chip,
    );
  }
}
