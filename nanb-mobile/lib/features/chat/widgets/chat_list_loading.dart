import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';

/// Shown during the cold-start disk read, before hydration completes — a
/// quiet spinner instead of flashing the "no conversations yet" empty state
/// at a user who actually has chats. If the read fails or takes far too long,
/// says so and offers a retry.
class ChatListLoading extends StatefulWidget {
  const ChatListLoading({
    super.key,
    required this.failed,
    required this.onRetry,
    this.stallAfter = const Duration(seconds: 30),
  });

  final bool failed;
  final VoidCallback onRetry;
  final Duration stallAfter;

  @override
  State<ChatListLoading> createState() => _ChatListLoadingState();
}

class _ChatListLoadingState extends State<ChatListLoading> {
  Timer? _stall;
  bool _stalled = false;

  @override
  void initState() {
    super.initState();
    _stall = Timer(widget.stallAfter, () {
      if (mounted) setState(() => _stalled = true);
    });
  }

  @override
  void dispose() {
    _stall?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final spinner = SizedBox(
      width: 26,
      height: 26,
      child: CircularProgressIndicator(strokeWidth: 2, color: t.textFaint),
    );
    if (!widget.failed && !_stalled) return Center(child: spinner);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            spinner,
            const SizedBox(height: 16),
            Text(
              widget.failed
                  ? "Couldn't load your chats. Trying again…"
                  : 'Loading your chats is taking longer than usual. If '
                      'retrying does not help, close the app and open it again.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: t.textMuted, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextButton(onPressed: widget.onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
