import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';
import '../../media_pipeline.dart';
import '../avatar_image.dart';

/// A group's round avatar in the chat list: its photo, else a group glyph.
class GroupListAvatar extends StatelessWidget {
  const GroupListAvatar({
    super.key,
    required this.name,
    this.avatar,
    this.size = 40,
  });

  final String name;
  final MediaDescriptor? avatar;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (avatar != null) {
      return AvatarImage(name: name, descriptor: avatar, size: size);
    }
    final t = DesignTokens.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: t.surfaceAlt, shape: BoxShape.circle),
      child: Icon(Icons.group_outlined, size: size * 0.5, color: t.textMuted),
    );
  }
}
