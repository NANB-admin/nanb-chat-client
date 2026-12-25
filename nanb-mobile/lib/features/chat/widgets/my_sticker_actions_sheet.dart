import 'package:flutter/material.dart';

import '../models/my_sticker_action.dart';

/// The menu opened by long-pressing one of the user's own stickers. Returns
/// the chosen action, or null when dismissed.
class MyStickerActionsSheet extends StatelessWidget {
  const MyStickerActionsSheet({super.key, required this.hasClip});

  /// Whether the sticker already carries a voice clip.
  final bool hasClip;

  static Future<MyStickerAction?> show(
    BuildContext context, {
    required bool hasClip,
  }) {
    return showModalBottomSheet<MyStickerAction>(
      context: context,
      builder: (_) => MyStickerActionsSheet(hasClip: hasClip),
    );
  }

  @override
  Widget build(BuildContext context) {
    void pick(MyStickerAction action) => Navigator.pop(context, action);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasClip)
            ListTile(
              key: const ValueKey('sticker-action-play-clip'),
              leading: const Icon(Icons.play_arrow_rounded),
              title: const Text('Play voice clip'),
              onTap: () => pick(MyStickerAction.playClip),
            ),
          ListTile(
            key: const ValueKey('sticker-action-record-clip'),
            leading: const Icon(Icons.mic_none),
            title: Text(hasClip ? 'Replace voice clip' : 'Add voice clip'),
            subtitle: const Text('Up to 6 seconds, played when tapped'),
            onTap: () => pick(MyStickerAction.recordClip),
          ),
          if (hasClip)
            ListTile(
              key: const ValueKey('sticker-action-remove-clip'),
              leading: const Icon(Icons.mic_off_outlined),
              title: const Text('Remove voice clip'),
              onTap: () => pick(MyStickerAction.removeClip),
            ),
          ListTile(
            key: const ValueKey('sticker-action-remove'),
            leading: const Icon(Icons.delete_outline),
            title: const Text('Remove sticker'),
            onTap: () => pick(MyStickerAction.remove),
          ),
        ],
      ),
    );
  }
}
