import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/widgets/app_icon.dart';
import '../models/chat_message.dart';
import '../models/message_kind.dart';
import 'bubble_style.dart';

/// Stands in for a view-once message in the thread. It never shows the content:
/// the recipient taps it to open the viewer once; afterwards, and always on the
/// sender's side, it only says what it was and whether it was opened.
class ViewOnceBubble extends StatelessWidget {
  const ViewOnceBubble({
    super.key,
    required this.message,
    required this.time,
    this.onOpen,
    this.onRetry,
  });

  final ChatMessage message;
  final String time;

  /// Opens it. Null when it can't be opened here (ours, opened, or not yet sent).
  final VoidCallback? onOpen;

  /// Re-sends our own message that failed to send.
  final VoidCallback? onRetry;

  static String kindLabel(MessageKind kind) => switch (kind) {
        MessageKind.image => 'Photo',
        MessageKind.video => 'Video',
        MessageKind.voice => 'Voice message',
        _ => 'Message',
      };

  /// The line shown for a view-once message in the chat list.
  static String label(ChatMessage m) {
    if (m.viewOnceOpenedAt != null) return 'Opened';
    return '${kindLabel(m.kind)} · View once';
  }

  String get _subtitle {
    if (message.viewOnceOpenedAt != null) return 'Opened · $time';
    if (onOpen != null) return 'Tap to open · $time';
    return time;
  }

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final mine = message.mine;
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: BubbleStyle.maxWidth(context)),
      padding: BubbleStyle.padding,
      decoration: BoxDecoration(
        color: mine ? t.bubbleOut : t.bubbleIn,
        borderRadius: BubbleStyle.radius(mine: mine),
        border: mine ? null : Border.all(color: t.bubbleInBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.accentContainer,
              shape: BoxShape.circle,
            ),
            child: AppIcon('view_once', size: 22, color: t.accent),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'View once ${kindLabel(message.kind).toLowerCase()}',
                  style: TextStyle(
                    fontSize: 15,
                    height: 20 / 15,
                    fontWeight: FontWeight.w600,
                    color: mine ? t.bubbleOutText : t.text,
                  ),
                ),
                Text(
                  _subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    color: mine ? t.bubbleOutMuted : t.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    // Our own message still going out, or stuck: said underneath, never on top,
    // because the bubble is too small for an overlay to leave the label legible.
    final status = !mine
        ? null
        : message.failed
            ? GestureDetector(
                onTap: onRetry,
                child: Text('Not sent · Tap to retry',
                    style: TextStyle(fontSize: 11, color: t.danger)),
              )
            : message.uploading ||
                    (message.outboxId != null && message.outboxId!.isNotEmpty)
                ? Text('Sending…',
                    style: TextStyle(fontSize: 11, color: t.textFaint))
                : null;
    final Widget content;
    if (status != null) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          bubble,
          Padding(padding: const EdgeInsets.only(top: 3, right: 2), child: status),
        ],
      );
    } else if (onOpen != null) {
      content = Semantics(
        button: true,
        label: 'Open ${kindLabel(message.kind).toLowerCase()}, view once',
        child: GestureDetector(onTap: onOpen, child: bubble),
      );
    } else {
      content = bubble;
    }
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: content,
    );
  }
}
