import '../models/emoji_category.dart';
import '../models/emoji_keywords.dart';

/// Offline search over the picker's emoji catalogue.
class EmojiSearch {
  EmojiSearch._();

  /// Emoji matching [query]: every word typed must start one of the emoji's
  /// keywords. Emoji matching whole words come first, otherwise catalogue order.
  static List<String> find(String query) {
    final terms = query.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((t) => t.isEmpty);
    if (terms.isEmpty) return const [];
    final exact = <String>{};
    final partial = <String>{};
    for (final category in kEmojiCategories) {
      for (final emoji in category.emoji) {
        final words = (kEmojiKeywords[emoji] ?? '').split(' ');
        if (terms.every(words.contains)) {
          exact.add(emoji);
        } else if (terms.every((t) => words.any((w) => w.startsWith(t)))) {
          partial.add(emoji);
        }
      }
    }
    return [...exact, ...partial];
  }
}
