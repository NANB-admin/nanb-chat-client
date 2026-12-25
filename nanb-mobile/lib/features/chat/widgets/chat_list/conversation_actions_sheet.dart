import 'package:flutter/material.dart';

import '../../conversations_notifier.dart';
import '../../models/conversation.dart';

/// Long-press menu on a chat-list row: pin / mute / archive / delete.
void showConversationActions(
  BuildContext context, {
  required Conversation conversation,
  required ConversationsNotifier notifier,
  required VoidCallback onDelete,
}) {
  final c = conversation;
  showModalBottomSheet<void>(
    context: context,
    builder: (sheetCtx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading:
                Icon(c.pinned ? Icons.push_pin : Icons.push_pin_outlined),
            title: Text(c.pinned ? 'Unpin' : 'Pin to top'),
            onTap: () {
              Navigator.pop(sheetCtx);
              notifier.setPinned(c.id, !c.pinned);
            },
          ),
          ListTile(
            leading: Icon(c.muted
                ? Icons.notifications_off
                : Icons.notifications_outlined),
            title: Text(c.muted ? 'Unmute' : 'Mute notifications'),
            onTap: () {
              Navigator.pop(sheetCtx);
              notifier.setMuted(c.id, !c.muted);
            },
          ),
          ListTile(
            leading: Icon(c.archived
                ? Icons.unarchive_outlined
                : Icons.archive_outlined),
            title: Text(c.archived ? 'Unarchive' : 'Archive'),
            onTap: () {
              Navigator.pop(sheetCtx);
              notifier.setArchived(c.id, !c.archived);
            },
          ),
          const Divider(height: 8),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Delete'),
            onTap: () {
              Navigator.pop(sheetCtx);
              onDelete();
            },
          ),
        ],
      ),
    ),
  );
}
