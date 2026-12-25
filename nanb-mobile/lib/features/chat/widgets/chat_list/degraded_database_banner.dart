import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';

/// Warns that the on-disk database couldn't be opened and nothing is being
/// saved; offers a reset that restores persistence.
class DegradedDatabaseBanner extends StatelessWidget {
  const DegradedDatabaseBanner({super.key, required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: t.warn.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 18, color: t.warn),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              "Local history unavailable on this device — messages aren't being "
              'saved. Tap Reset to fix.',
              style: TextStyle(fontSize: 12, color: t.text, height: 1.3),
            ),
          ),
          TextButton(
            onPressed: onReset,
            style: TextButton.styleFrom(foregroundColor: t.warn),
            child: const Text(
              'RESET',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
