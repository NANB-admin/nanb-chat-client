import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../models/emoji_category.dart';
import '../services/emoji_search.dart';
import 'emoji_category_grid_view.dart';

/// A search field over the emoji catalogue with a grid of the matches below.
/// Shared by the composer's panel and the reaction picker.
class EmojiSearchView extends StatefulWidget {
  const EmojiSearchView({super.key, required this.onTap});

  final ValueChanged<String> onTap;

  @override
  State<EmojiSearchView> createState() => _EmojiSearchViewState();
}

class _EmojiSearchViewState extends State<EmojiSearchView> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final matches = EmojiSearch.find(_query);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: SizedBox(
            height: 40,
            child: TextField(
              onChanged: (q) => setState(() => _query = q),
              textInputAction: TextInputAction.search,
              style: TextStyle(color: t.text, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Search emoji',
                hintStyle: TextStyle(color: t.textFaint),
                prefixIcon: Icon(Icons.search, size: 18, color: t.textMuted),
                filled: true,
                fillColor: t.surfaceAlt,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: matches.isEmpty
              ? Center(
                  child: Text(
                    _query.trim().isEmpty
                        ? 'Type to search, e.g. "laugh"'
                        : 'No emoji found',
                    style: TextStyle(color: t.textMuted),
                  ),
                )
              : EmojiCategoryGridView(
                  category: EmojiCategory('', matches),
                  onTap: widget.onTap,
                ),
        ),
      ],
    );
  }
}
