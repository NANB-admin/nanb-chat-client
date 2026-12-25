import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';
import '../../conversations_notifier.dart';
import '../history_wait_notice.dart';

/// Shown when there are no conversations at all.
class ChatListEmptyState extends StatefulWidget {
  const ChatListEmptyState({super.key, required this.notifier});

  final ConversationsNotifier notifier;

  @override
  State<ChatListEmptyState> createState() => _ChatListEmptyStateState();
}

class _ChatListEmptyStateState extends State<ChatListEmptyState> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // The "loading history" wait is time-bounded, so re-check it on a slow tick
    // (nothing else rebuilds an empty list once the chats stop arriving).
    _tick = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.notifier.awaitingHistory) {
      return HistoryWaitNotice(
        onContinue: () => setState(widget.notifier.stopAwaitingHistory),
      );
    }
    final t = DesignTokens.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.chat_bubble_outline, size: 56, color: t.textFaint),
            const SizedBox(height: 16),
            Text(
              'No conversations yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: t.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap + to find someone by their @handle and start chatting.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: t.textMuted, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}
