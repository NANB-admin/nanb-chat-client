import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';
import 'unread_badge.dart';

/// One pill of the chat-list filter row.
class ChatFilterChip extends StatelessWidget {
  const ChatFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count = 0,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? t.accent : t.surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w500,
                    color: selected ? t.accentOn : t.textMuted,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 6),
                  UnreadBadge(count: count),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
