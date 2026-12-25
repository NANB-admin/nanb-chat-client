import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';

/// One emoji on its rounded tile.
class EmojiTile extends StatelessWidget {
  const EmojiTile({super.key, required this.emoji, required this.onTap});

  final String emoji;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DesignTokens.of(context).surfaceAlt,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onTap(emoji),
        child: Center(
          child: Text(emoji, style: const TextStyle(fontSize: 22)),
        ),
      ),
    );
  }
}
