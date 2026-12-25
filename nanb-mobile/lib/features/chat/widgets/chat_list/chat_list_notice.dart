import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';

/// Centred line shown when the list has nothing to show for the current view.
class ChatListNotice extends StatelessWidget {
  const ChatListNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            color: DesignTokens.of(context).textMuted,
          ),
        ),
      ),
    );
  }
}
