import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';
import '../../../../app/widgets/app_icon.dart';
import '../../media_pipeline.dart';
import '../../models/conversation.dart';
import '../../models/conversation_kind.dart';
import '../../services/chat_list_time.dart';
import '../avatar_image.dart';
import 'chat_list_preview.dart';
import 'group_list_avatar.dart';
import 'request_badge.dart';
import 'unread_badge.dart';

/// One conversation in the chat list.
class ChatListRow extends StatelessWidget {
  const ChatListRow({
    super.key,
    required this.conversation,
    required this.name,
    required this.onTap,
    required this.onLongPress,
    this.avatar,
    this.selected = false,
  });

  final Conversation conversation;
  final String name;
  final MediaDescriptor? avatar;

  /// Open in the right pane of the two-pane layout.
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final c = conversation;
    final lastTs = c.lastMessage?.serverTs;
    return Material(
      color: selected ? t.surfaceAlt : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: c.kind == ConversationKind.group
                    ? GroupListAvatar(name: name, avatar: avatar)
                    : AvatarImage(name: name, descriptor: avatar, size: 40),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.border)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                height: 24 / 16,
                                fontWeight: FontWeight.w700,
                                color: t.text,
                              ),
                            ),
                          ),
                          if (c.pending) ...[
                            const SizedBox(width: 6),
                            const RequestBadge(),
                          ],
                          if (lastTs != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              formatChatListTime(lastTs),
                              style: TextStyle(
                                fontSize: 14,
                                height: 20 / 14,
                                color: t.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(child: ChatListPreview(conversation: c)),
                          if (c.pinned) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.push_pin, size: 16, color: t.textMuted),
                          ],
                          if (c.muted) ...[
                            const SizedBox(width: 6),
                            AppIcon(
                              'bell_slash',
                              size: 20,
                              color: t.textMuted,
                            ),
                          ],
                          if (c.unreadCount > 0) ...[
                            const SizedBox(width: 6),
                            UnreadBadge(count: c.unreadCount),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
