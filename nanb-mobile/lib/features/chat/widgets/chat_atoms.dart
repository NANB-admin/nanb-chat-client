import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';

const TextStyle _pillText =
    TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500);

BoxDecoration _pill(DesignTokens t) => BoxDecoration(
      color: t.surface.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(12),
    );

/// "Today" / day pill between messages.
class DaySeparator extends StatelessWidget {
  const DaySeparator({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: _pill(t),
          child: Text(label, style: _pillText.copyWith(color: t.textMuted)),
        ),
      ),
    );
  }
}

/// In-chat system line (join / leave / rename). Pill-shaped.
class SystemLine extends StatelessWidget {
  const SystemLine({super.key, required this.text, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: _pill(t),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: t.textMuted),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: _pillText.copyWith(color: t.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
