import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/widgets/app_icon.dart';

/// The outlined "Create" pill pinned at the end of the topic row.
class CreateTopicButton extends StatelessWidget {
  const CreateTopicButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Tooltip(
      message: 'New topic',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: t.borderStrong),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon('plus_small', size: 16, color: t.accent),
                const SizedBox(width: 4),
                Text(
                  'Create',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: t.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
