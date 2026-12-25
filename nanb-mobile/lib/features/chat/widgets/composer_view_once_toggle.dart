import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/widgets/app_icon.dart';

/// The composer's "view once" switch.
class ComposerViewOnceToggle extends StatelessWidget {
  const ComposerViewOnceToggle({
    super.key,
    required this.on,
    required this.onToggle,
  });

  final bool on;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Semantics(
      button: true,
      toggled: on,
      label: 'View once',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onToggle,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? t.accentContainer : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: AppIcon(
                on ? 'view_once_on' : 'view_once_off',
                size: 20,
                color: on ? t.accent : t.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
