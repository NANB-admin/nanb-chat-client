import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/widgets/app_icon.dart';

/// The chat header's 40px round back button.
class ChatBackButton extends StatelessWidget {
  const ChatBackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    // The drawn button has a dark fill baked in, so light mode draws its own.
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: 'Back',
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 40, height: 40),
      icon: dark
          ? const AppIcon('back_button', size: 40)
          : DecoratedBox(
              decoration: BoxDecoration(
                color: t.surface,
                shape: BoxShape.circle,
                border: Border.all(color: t.borderStrong, width: 0.5),
              ),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(Icons.chevron_left, size: 24, color: t.text),
              ),
            ),
    );
  }
}
