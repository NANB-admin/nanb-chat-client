import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/composer_draft_store.dart';

void main() {
  test('a saved draft is returned for its chat', () {
    final store = ComposerDraftStore()..save('a', 'hello');
    expect(store.draftOf('a'), 'hello');
  });

  test('a chat with no draft returns empty text', () {
    expect(ComposerDraftStore().draftOf('a'), '');
  });

  test('drafts of different chats are kept apart', () {
    final store = ComposerDraftStore()
      ..save('a', 'one')
      ..save('b', 'two');
    expect(store.draftOf('a'), 'one');
  });

  test('saving blank text removes the draft', () {
    final store = ComposerDraftStore()
      ..save('a', 'hello')
      ..save('a', '  ');
    expect(store.draftOf('a'), '');
  });

  test('clearing forgets every draft', () {
    final store = ComposerDraftStore()
      ..save('a', 'one')
      ..clear();
    expect(store.draftOf('a'), '');
  });
}
