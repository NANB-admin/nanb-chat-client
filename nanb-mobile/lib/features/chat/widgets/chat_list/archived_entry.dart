import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';

/// The row leading to the Archived folder.
class ArchivedEntry extends StatelessWidget {
  const ArchivedEntry({super.key, required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final muted = TextStyle(fontSize: 14, color: t.textMuted);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              child: Icon(Icons.archive_outlined, size: 20, color: t.textMuted),
            ),
            const SizedBox(width: 8),
            Text(
              'Archived',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: t.text,
              ),
            ),
            const Spacer(),
            Text('$count', style: muted),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 18, color: t.textFaint),
          ],
        ),
      ),
    );
  }
}
