import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';
import '../../models/conversation.dart';
import '../../models/message_kind.dart';
import '../../models/system_event.dart';
import '../../services/sticker_marker.dart';
import '../message_status_ticks.dart';
import '../view_once_bubble.dart';

/// The last-message line of a chat row, with delivery ticks when it is mine.
class ChatListPreview extends StatelessWidget {
  const ChatListPreview({super.key, required this.conversation});

  final Conversation conversation;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final last = conversation.lastMessage;
    // System messages (call logs, key-change notices) carry a JSON body:
    // render the human-readable line, without ticks.
    final isSystem = last?.kind == MessageKind.system;
    final body = last == null
        ? '(no messages)'
        : isSystem
            ? (SystemEvent.tryDecode(last.body)?.displayText ?? '')
            : last.viewOnce
                ? ViewOnceBubble.label(last)
                : StickerMarker.isSticker(last)
                    ? '🏷️ Sticker'
                    : last.body;
    return Row(
      children: [
        if (last != null && last.mine && !isSystem) ...[
          MessageStatusTicks(message: last, t: t, size: 16),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(
            body,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, height: 20 / 14, color: t.textMuted),
          ),
        ),
      ],
    );
  }
}
