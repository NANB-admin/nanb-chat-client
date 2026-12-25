import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';

/// The empty chat list of a device that was just linked or recovered: its chats
/// may be on their way from another device, so say so rather than "No
/// conversations yet" (which reads as lost chats), and let the user move on.
class HistoryWaitNotice extends StatelessWidget {
  const HistoryWaitNotice({super.key, required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: t.textFaint),
            ),
            const SizedBox(height: 16),
            Text(
              'Loading your chat history…',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w500, color: t.text),
            ),
            const SizedBox(height: 8),
            Text(
              'If another of your devices is signed in and has chats, it sends '
              'them here while it is open.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: t.textMuted, height: 1.4),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: onContinue,
              child: const Text('Continue without history'),
            ),
          ],
        ),
      ),
    );
  }
}
