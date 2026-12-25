import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../media_pipeline.dart';
import 'avatar_image.dart';
import 'chat_back_button.dart';
import 'chat_header_actions.dart';

/// The chat header: back button, avatar + name (+ sub-line and verified
/// shield), and the call / menu pill.
class ChatTopBar extends StatelessWidget implements PreferredSizeWidget {
  const ChatTopBar({
    super.key,
    required this.name,
    this.sub,
    this.avatar,
    this.verified = false,
    this.isGroup = false,
    this.onBack,
    this.showBack = true,
    this.onTitleTap,
    this.onCall,
    this.onVideoCall,
    this.menuActions = const {},
  });

  final String name;

  /// The 1:1 peer's avatar descriptor (encrypted media), or null for initials.
  final MediaDescriptor? avatar;

  /// Renders a group glyph instead of the peer-initials avatar — groups
  /// otherwise looked identical to a 1:1 with the group's name.
  final bool isGroup;

  /// Optional sub-line under the name (e.g. member count for groups).
  /// Hidden when null.
  final String? sub;
  final bool verified;
  final VoidCallback? onBack;

  /// False in the two-pane layout, where the list is always visible beside
  /// the thread so there is nothing to go back to.
  final bool showBack;

  /// Tapped when the user touches the avatar / name / sub-line area.
  /// Production wires this to the contact profile route.
  final VoidCallback? onTitleTap;

  /// Places a voice call. Non-null only for a callable 1:1 (accepted,
  /// non-blocked).
  final VoidCallback? onCall;

  /// Places a video call. Same gating as [onCall].
  final VoidCallback? onVideoCall;

  /// Overflow (⋮) menu entries: label → action. Empty map hides the button.
  final Map<String, VoidCallback> menuActions;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Container(
      color: t.bg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          if (showBack) ...[
            ChatBackButton(
              onPressed: onBack ?? () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: 24),
          ],
          Expanded(
            child: InkWell(
              onTap: onTitleTap,
              child: Row(
                children: [
                  if (isGroup && avatar == null)
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: t.surfaceAlt,
                        shape: BoxShape.circle,
                      ),
                      child:
                          Icon(Icons.group_outlined, size: 16, color: t.textMuted),
                    )
                  else
                    AvatarImage(name: name, descriptor: avatar, size: 32),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 20 / 14,
                                  fontWeight: FontWeight.w700,
                                  color: t.text,
                                ),
                              ),
                            ),
                            if (verified) ...[
                              const SizedBox(width: 6),
                              Icon(Icons.shield_outlined, size: 12, color: t.accent),
                            ],
                          ],
                        ),
                        if (sub != null)
                          Text(
                            sub!,
                            style: TextStyle(fontSize: 12, color: t.textMuted),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          ChatHeaderActions(
            onCall: onCall,
            onVideoCall: onVideoCall,
            menuActions: menuActions,
          ),
        ],
      ),
    );
  }
}
