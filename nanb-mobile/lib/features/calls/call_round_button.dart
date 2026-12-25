import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../app/inter_style.dart';

/// Circular call-control button with a caption (accept / decline / mute / end…),
/// shared by the 1:1 and group call screens.
class CallRoundButton extends StatelessWidget {
  const CallRoundButton({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.iconColor = Colors.white,
  });
  final IconData icon;
  final Color color;
  final Color iconColor;
  final String label;

  /// Null disables the button (dimmed) — e.g. flip while the camera is off.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final disabled = onTap == null;
    return Opacity(
      opacity: disabled ? 0.4 : 1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: color,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Icon(icon, color: iconColor, size: 24),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(label, style: interStyle(fontSize: 11, color: t.textMuted)),
        ],
      ),
    );
  }
}
