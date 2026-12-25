import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/emoji_category.dart';
import 'package:nanb_chat/features/chat/models/emoji_keywords.dart';
import 'package:nanb_chat/features/chat/services/emoji_search.dart';

void main() {
  test('finds an emoji by an everyday word', () {
    expect(EmojiSearch.find('lol'), contains('😂'));
  });

  test('matches the start of a word, ignoring case', () {
    expect(EmojiSearch.find('PIZ'), contains('🍕'));
  });

  test('every word of the query has to match', () {
    expect(EmojiSearch.find('red heart').first, '❤️');
  });

  test('whole-word matches come before prefix matches', () {
    final found = EmojiSearch.find('car');

    expect(found.indexOf('🚗'), lessThan(found.indexOf('🎠')));
  });

  test('a blank query finds nothing', () {
    expect(EmojiSearch.find('   '), isEmpty);
  });

  test('every emoji in the picker can be searched', () {
    final unsearchable = [
      for (final c in kEmojiCategories)
        for (final e in c.emoji)
          if (!kEmojiKeywords.containsKey(e)) e,
    ];

    expect(unsearchable, isEmpty);
  });
}
