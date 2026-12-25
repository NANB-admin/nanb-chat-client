import 'dart:convert';

import '../../../core/secure_storage/secure_storage.dart';
import '../models/topic_view.dart';

/// Counts the messages that arrived in each topic while it was not on screen.
/// This device only; the chat's own unread count and read receipts are
/// unaffected.
class TopicUnreadService {
  TopicUnreadService({SecureStorage? storage, void Function()? onChanged})
      : _storage = storage,
        _onChanged = onChanged;

  static const storageKey = 'chat.topic_unread';

  final SecureStorage? _storage;
  final void Function()? _onChanged;

  /// Conversation id -> topic id ('' for General) -> count.
  Map<String, Map<String, int>>? _counts;
  final Map<String, TopicView> _onScreen = {};

  int countOf(String conversationId, String? topicId) =>
      _counts?[conversationId]?[topicId ?? ''] ?? 0;

  /// The view open for a conversation, or null once its thread is closed.
  /// Everything in the view counts as seen.
  Future<void> setOnScreen(String conversationId, TopicView? view) async {
    if (view == null) {
      _onScreen.remove(conversationId);
      return;
    }
    _onScreen[conversationId] = view;
    final counts = await _load();
    final chat = counts[conversationId];
    if (chat == null) return;
    if (view.isAll) {
      chat.clear();
    } else {
      chat.remove(view.topicId ?? '');
    }
    await _save();
  }

  Future<void> noteArrival(String conversationId, String? topicId) async {
    final view = _onScreen[conversationId];
    if (view != null && view.includesTopic(topicId)) return;
    final chat = (await _load())[conversationId] ??= {};
    chat[topicId ?? ''] = (chat[topicId ?? ''] ?? 0) + 1;
    // No redraw from here: the received message already causes one.
    await _save(redraw: false);
  }

  Future<void> forget(String conversationId, String topicId) async {
    (await _load())[conversationId]?.remove(topicId);
    await _save();
  }

  Future<Map<String, Map<String, int>>> _load() async {
    final loaded = _counts;
    if (loaded != null) return loaded;
    final raw = await _storage?.getString(storageKey);
    return _counts ??= {
      if (raw != null)
        for (final chat
            in (jsonDecode(raw) as Map<String, Object?>).entries)
          chat.key: Map<String, int>.from(chat.value as Map<String, Object?>),
    };
  }

  Future<void> _save({bool redraw = true}) async {
    if (redraw) _onChanged?.call();
    await _storage?.putString(storageKey, jsonEncode(_counts));
  }
}
