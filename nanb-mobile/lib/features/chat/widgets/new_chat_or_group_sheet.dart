import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/design_tokens.dart';
import '../../../app/router.dart';
import '../../../app/widgets/app_icon.dart';
import '../../../app/widgets/app_sheet.dart';

/// Bottom sheet shown when the FAB on `ChatListScreen` is tapped (Plan C
/// §10.2). Offers two creation entry points: a regular 1:1 chat or a new
/// group conversation. Closes itself before navigating so the back button
/// returns to the chat list cleanly.
class NewChatOrGroupSheet extends StatelessWidget {
  const NewChatOrGroupSheet({super.key});

  static const String newGroupRoute = '/chat-list/new-group';

  @override
  Widget build(BuildContext context) {
    return AppSheet(
      title: 'Create',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _row(
            context,
            icon: 'chats',
            label: 'New chat',
            onTap: () {
              Navigator.of(context).pop();
              context.push(Routes.newChat);
            },
          ),
          const SizedBox(height: 8),
          _row(
            context,
            icon: 'users',
            label: 'New group',
            onTap: () {
              Navigator.of(context).pop();
              context.push(newGroupRoute);
            },
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required String icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final t = DesignTokens.of(context);
    return Material(
      color: t.surfaceAlt,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              AppIcon(icon, size: 24, color: t.accent),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: t.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
