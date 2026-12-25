import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../models/emoji_category.dart';
import 'emoji_tile.dart';

/// Renders one [EmojiCategory]'s emoji as a grid of tiles (6 columns on a
/// phone), calling [onTap] with the tapped emoji. Shared by the composer's
/// inline picker and the reaction picker so both look and behave identically.
class EmojiCategoryGridView extends StatelessWidget {
  const EmojiCategoryGridView({
    super.key,
    required this.category,
    required this.onTap,
    this.recent = const [],
  });

  final EmojiCategory category;
  final ValueChanged<String> onTap;

  /// Shown in their own labelled section above the category when not empty.
  final List<String> recent;

  // Cell width is capped rather than the column count fixed: a phone gets 6
  // columns, a wide browser window gets more.
  static const _delegate = SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 60,
    mainAxisExtent: 42,
    mainAxisSpacing: 8,
    crossAxisSpacing: 8,
  );

  Widget _grid(List<String> emoji) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        sliver: SliverGrid(
          gridDelegate: _delegate,
          delegate: SliverChildBuilderDelegate(
            (_, i) => EmojiTile(emoji: emoji[i], onTap: onTap),
            childCount: emoji.length,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return CustomScrollView(
      slivers: [
        if (recent.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Recently used',
                style: TextStyle(fontSize: 14, color: t.textMuted),
              ),
            ),
          ),
          _grid(recent),
          SliverToBoxAdapter(child: Divider(color: t.border, height: 8)),
        ],
        _grid(category.emoji),
      ],
    );
  }
}
