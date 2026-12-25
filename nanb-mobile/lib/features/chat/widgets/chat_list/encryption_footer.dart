import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';
import '../../../../app/widgets/app_icon.dart';

/// The end-to-end encryption note under the chat list.
class EncryptionFooter extends StatelessWidget {
  const EncryptionFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppIcon('lock', size: 16, color: t.textMuted),
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              TextSpan(
                text: 'Your personal messages are ',
                children: [
                  TextSpan(
                    text: 'end-to-end encrypted',
                    style: TextStyle(color: t.accent),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                color: t.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
