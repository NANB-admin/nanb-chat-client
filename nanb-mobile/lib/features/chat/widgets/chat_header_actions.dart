import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/widgets/app_icon.dart';

/// The joined pill at the right of the chat header: video, voice call and the
/// overflow menu. Each part is shown only when it has something to do.
class ChatHeaderActions extends StatelessWidget {
  const ChatHeaderActions({
    super.key,
    this.onCall,
    this.onVideoCall,
    this.menuActions = const {},
  });

  final VoidCallback? onCall;
  final VoidCallback? onVideoCall;

  /// Overflow (⋮) menu entries: label → action.
  final Map<String, VoidCallback> menuActions;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final parts = <Widget>[
      if (onVideoCall != null)
        _button(
          key: const ValueKey('chat-video-call-button'),
          tooltip: 'Video call',
          icon: AppIcon('video', size: 22, color: t.text),
          onPressed: onVideoCall,
        ),
      if (onCall != null)
        _button(
          key: const ValueKey('chat-call-button'),
          tooltip: 'Voice call',
          icon: AppIcon('phone', size: 22, color: t.text),
          onPressed: onCall,
        ),
      if (menuActions.isNotEmpty)
        SizedBox(
          width: 40,
          child: PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: t.text),
            iconSize: 20,
            padding: EdgeInsets.zero,
            color: t.surface,
            onSelected: (label) => menuActions[label]?.call(),
            itemBuilder: (context) => [
              for (final label in menuActions.keys)
                PopupMenuItem<String>(
                  value: label,
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 14, color: t.text),
                  ),
                ),
            ],
          ),
        ),
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: t.borderStrong, width: 0.5),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, part) in parts.indexed) ...[
              if (index > 0)
                Container(width: 1, height: 18, color: t.borderStrong),
              part,
            ],
          ],
        ),
      ),
    );
  }

  Widget _button({
    required Key key,
    required String tooltip,
    required Widget icon,
    required VoidCallback? onPressed,
  }) =>
      IconButton(
        key: key,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: icon,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 40, height: 38),
      );
}
