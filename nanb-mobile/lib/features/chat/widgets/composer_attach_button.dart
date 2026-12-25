import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/widgets/app_icon.dart';

/// The round "+" left of the composer. Disabled when [onPressed] is null.
class ComposerAttachButton extends StatelessWidget {
  const ComposerAttachButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Tooltip(
      message: 'Attach',
      child: Material(
        color: t.surface,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: AppIcon(
                'plus_composer',
                color: onPressed == null ? t.textFaint : t.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
