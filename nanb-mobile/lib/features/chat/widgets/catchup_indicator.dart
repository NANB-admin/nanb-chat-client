import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';

/// Slim, non-blocking "Updating…" strip shown at the top of the chat list while
/// the first catch-up drain is still pulling a backlog.
///
/// The list underneath is already loaded from the local DB, so this must never
/// veil or block it: it is a thin progress bar plus a small caption, wrapped in
/// [IgnorePointer] so every tap falls through to the list.
class CatchupIndicator extends StatelessWidget {
  const CatchupIndicator({super.key, required this.t});

  final DesignTokens t;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(
              minHeight: 2,
              color: t.accent,
              backgroundColor: t.border,
            ),
            Container(
              color: t.surface.withValues(alpha: 0.9),
              padding: const EdgeInsets.symmetric(vertical: 3),
              alignment: Alignment.center,
              child: Text(
                'Updating…',
                style: TextStyle(color: t.textFaint, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
