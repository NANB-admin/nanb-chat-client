import 'package:flutter/material.dart';

/// Asks before an edit turns an animated sticker into a still one. Resolves to
/// true only when the user accepts losing the animation.
Future<bool> confirmFlattenSticker(BuildContext context) async {
  final accepted = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Make it a still sticker?'),
      content: const Text(
          'Editing keeps only the first frame. To keep the animation, cancel '
          'and tap "Use original".'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Make still'),
        ),
      ],
    ),
  );
  return accepted ?? false;
}
