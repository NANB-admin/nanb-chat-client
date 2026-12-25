import 'dart:async';

import 'package:flutter/foundation.dart';

import 'models/chat_message.dart';
import 'models/topic.dart';
import 'models/topic_view.dart';
import 'services/topic_service.dart';

/// The topic state of one open chat thread: which view is showing and which
/// messages are selected for moving.
class ThreadTopicsController extends ChangeNotifier {
  ThreadTopicsController(
    this.service,
    this.conversationId, {
    required List<ChatMessage> Function() messages,
  }) : _messages = messages;

  final TopicService service;
  final String conversationId;

  /// Every loaded message of the chat, whatever the view.
  final List<ChatMessage> Function() _messages;

  TopicView _view = const TopicView.all();
  final Set<String> _selected = {};

  TopicView get view => _view;
  bool get selecting => _selected.isNotEmpty;
  int get selectedCount => _selected.length;
  List<Topic> get topics => service.topicsOf(conversationId);

  /// Loads the topics and returns to the view last open for this chat.
  Future<void> start() async {
    await service.load(conversationId);
    open(service.lastViewOf(conversationId));
    // A message may name a topic this device has lost; ask for the list.
    unawaited(service
        .requestMissing(conversationId, [for (final m in _messages()) m.topicId])
        .catchError((Object _) {}));
  }

  void open(TopicView view) {
    _view = view;
    _selected.clear();
    service.showing(conversationId, view);
    unawaited(service.unread.setOnScreen(conversationId, view));
    notifyListeners();
  }

  /// Falls back to All when the open topic has been deleted elsewhere.
  void leaveDeletedTopic() {
    final topicId = _view.topicId;
    if (topicId != null && service.isDeleted(conversationId, topicId)) {
      open(const TopicView.all());
    }
  }

  List<ChatMessage> visible(List<ChatMessage> messages) =>
      _view.isAll ? messages : messages.where(_view.includes).toList();

  bool isSelected(ChatMessage m) => _selected.contains(m.envelopeId);

  /// Only messages other devices can be told about can be moved.
  bool canMove(ChatMessage m) => m.clientMsgId != null;

  void toggle(ChatMessage m) {
    if (!canMove(m)) return;
    if (!_selected.remove(m.envelopeId)) _selected.add(m.envelopeId);
    notifyListeners();
  }

  void clearSelection() {
    _selected.clear();
    notifyListeners();
  }

  List<ChatMessage> get selectedMessages =>
      _messages().where(isSelected).toList();

  String nameOf(String? topicId) {
    if (topicId == null) return 'General';
    for (final t in topics) {
      if (t.id == topicId) return t.name;
    }
    return 'Topic';
  }

  /// The label a message carries in All: its topic, if it is in one.
  String? labelFor(ChatMessage m) {
    final topicId = m.topicId;
    return _view.isAll && topicId != null ? nameOf(topicId) : null;
  }

  /// Who a reply quotes, noting the topic if the original is now elsewhere.
  String? quotedWho(ChatMessage reply) {
    final who = reply.replyToSender;
    final stored = reply.replyToEnvelopeId;
    if (who == null || stored == null) return who;
    // `<envelopeId>[#<clientMsgId>]`, as `ReplyRef.storedId` writes it.
    final parts = stored.split('#');
    for (final m in _messages()) {
      if (m.envelopeId == parts.first ||
          (parts.length > 1 && m.clientMsgId == parts.last)) {
        return m.topicId == reply.topicId
            ? who
            : '$who · in ${nameOf(m.topicId)}';
      }
    }
    return who;
  }

  @override
  void dispose() {
    service.setViewedTopic(conversationId, null);
    unawaited(service.unread.setOnScreen(conversationId, null));
    super.dispose();
  }
}
