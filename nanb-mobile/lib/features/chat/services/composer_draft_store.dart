/// Unsent text per chat, kept in memory until the app closes. A chat's screen
/// saves what is in its text box when it is left and restores it on return.
class ComposerDraftStore {
  final Map<String, String> _drafts = {};

  /// The unsent text for [conversationId], or '' if there is none.
  String draftOf(String conversationId) => _drafts[conversationId] ?? '';

  /// Keeps [text] as the draft for [conversationId]; blank text clears it.
  void save(String conversationId, String text) {
    if (text.trim().isEmpty) {
      _drafts.remove(conversationId);
    } else {
      _drafts[conversationId] = text;
    }
  }

  /// Forgets every draft, e.g. on sign-out.
  void clear() => _drafts.clear();
}
