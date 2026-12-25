import 'package:flutter/foundation.dart';

import 'chat_message.dart';

/// What a chat thread is showing: every message (All), General, or one topic.
@immutable
class TopicView {
  const TopicView.all()
      : isAll = true,
        topicId = null;

  /// General when [topicId] is null.
  const TopicView.of(this.topicId) : isAll = false;

  static const general = TopicView.of(null);

  final bool isAll;
  final String? topicId;

  bool includesTopic(String? id) => isAll || id == topicId;

  bool includes(ChatMessage message) => includesTopic(message.topicId);

  @override
  bool operator ==(Object other) =>
      other is TopicView && other.isAll == isAll && other.topicId == topicId;

  @override
  int get hashCode => Object.hash(isAll, topicId);
}
