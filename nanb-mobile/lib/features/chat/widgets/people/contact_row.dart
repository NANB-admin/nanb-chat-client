import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';
import '../../media_pipeline.dart';
import '../avatar_image.dart';

/// One contact on the People screen.
class ContactRow extends StatelessWidget {
  const ContactRow({
    super.key,
    required this.name,
    required this.onTap,
    this.avatar,
  });

  final String name;
  final MediaDescriptor? avatar;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            AvatarImage(name: name, descriptor: avatar, size: 40),
            const SizedBox(width: 8),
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
          ],
        ),
      ),
    );
  }
}
