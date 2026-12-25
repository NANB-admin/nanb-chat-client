import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';
import '../../../../app/widgets/app_icon.dart';
import 'circle_action_button.dart';
import 'screen_title.dart';

/// Overflow, camera and new-chat buttons above the "Chats" title. In the
/// Archived folder it is a back button beside that folder's title instead.
class ChatListHeader extends StatelessWidget {
  const ChatListHeader({
    super.key,
    required this.onOverflow,
    required this.onNewChat,
    this.onCamera,
    this.onBackFromArchived,
  });

  final VoidCallback onOverflow;
  final VoidCallback onNewChat;

  /// Null hides the camera button (capture unsupported).
  final VoidCallback? onCamera;

  /// Non-null while the Archived folder is showing.
  final VoidCallback? onBackFromArchived;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final back = onBackFromArchived;
    if (back != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Back',
              icon: Icon(Icons.arrow_back, color: t.text),
              onPressed: back,
            ),
            const SizedBox(width: 4),
            const ScreenTitle('Archived'),
          ],
        ),
      );
    }
    final camera = onCamera;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleActionButton(
                tooltip: 'More',
                fill: t.surface,
                icon: Icon(Icons.more_horiz, size: 24, color: t.text),
                onPressed: onOverflow,
              ),
              const Spacer(),
              if (camera != null) ...[
                CircleActionButton(
                  tooltip: 'Camera',
                  fill: t.surface,
                  icon: AppIcon('camera', size: 22, color: t.text),
                  onPressed: camera,
                ),
                const SizedBox(width: 8),
              ],
              CircleActionButton(
                tooltip: 'New chat or group',
                fill: t.accent,
                icon: AppIcon('plus', size: 22, color: t.accentOn),
                onPressed: onNewChat,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const ScreenTitle('Chats'),
        ],
      ),
    );
  }
}
