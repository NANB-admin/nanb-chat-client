import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';

/// Marks where the messages that were unread when the chat was opened begin.
class NewMessagesDivider extends StatelessWidget {
  const NewMessagesDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final rule = Expanded(
      child: Container(height: 1, color: t.accent.withValues(alpha: 0.32)),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          rule,
          const SizedBox(width: 10),
          Text(
            'New messages',
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w600,
              color: t.accent,
            ),
          ),
          const SizedBox(width: 10),
          rule,
        ],
      ),
    );
  }
}
