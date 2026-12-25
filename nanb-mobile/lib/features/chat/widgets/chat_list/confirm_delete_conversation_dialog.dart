import 'package:flutter/material.dart';

import '../../models/conversation.dart';
import '../../models/conversation_kind.dart';

/// True when the user confirms deleting [conversation]. An admin deleting a
/// group disbands it for every member; anyone else just leaves.
Future<bool> confirmDeleteConversation(
  BuildContext context,
  Conversation conversation,
) async {
  final isGroup = conversation.kind == ConversationKind.group;
  final name = isGroup
      ? (conversation.groupName ?? '(unnamed group)')
      : conversation.peerUsername;
  final disband = isGroup && conversation.isSelfGroupAdmin;
  final ok = await showDialog<bool>(
    context: context,
    // The buttons close the DIALOG through its own context: the chat list sits
    // on a nested navigator, and popping that would remove it.
    builder: (dialogContext) => AlertDialog(
      title: Text(disband ? 'Delete $name for everyone?' : 'Delete $name?'),
      content: Text(
        disband
            ? 'This deletes the group and all its messages for every member, '
                'on all of their devices. This cannot be undone.'
            : isGroup
                ? "You'll leave the group and its messages will be deleted "
                    'from your devices.'
                : 'Deletes the messages from this device only. $name is not '
                    'notified and can still message you, which starts a new '
                    'conversation.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(disband ? 'Delete for everyone' : 'Delete'),
        ),
      ],
    ),
  );
  return ok == true;
}
