import 'package:flutter/material.dart';

import '../design_tokens.dart';

/// Right-hand pane shown in the two-pane layout while no chat is selected.
class EmptyDetailPane extends StatelessWidget {
  const EmptyDetailPane({super.key});

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    // Material, not a bare colour box: without it Flutter underlines the text.
    return Material(
      color: t.bg,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.chat_bubble_outline, size: 56, color: t.border),
            const SizedBox(height: 16),
            Text(
              'Select a chat to start messaging',
              style: TextStyle(color: t.text, fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}
