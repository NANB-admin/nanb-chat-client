import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/widgets/app_icon.dart';

/// The accent circle right of the composer: send, or record a voice note.
class ComposerSendButton extends StatelessWidget {
  const ComposerSendButton({
    super.key,
    required this.showSend,
    required this.onPressed,
  });

  /// False shows the microphone.
  final bool showSend;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    // A Material circle + InkWell (not a bare GestureDetector) so the whole
    // 48px target takes the tap, with a ripple confirming the press.
    return Tooltip(
      message: showSend ? 'Send' : 'Record voice message',
      child: Material(
        color: t.accent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: showSend
                  ? Icon(Icons.send, size: 22, color: t.accentOn)
                  : AppIcon('mic', color: t.accentOn),
            ),
          ),
        ),
      ),
    );
  }
}
