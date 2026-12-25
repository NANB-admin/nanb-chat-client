import 'dart:convert';

import 'field_version.dart';

/// An encrypted control payload that syncs chat topics. Like
/// `HistoryBackfill`, it has its own `_control` values and decoder.
sealed class TopicControl {
  const TopicControl(this.version);

  /// Last-writer-wins version of the change.
  final FieldVersion version;

  Map<String, Object> toJson();

  String encode() => jsonEncode({
        ...toJson(),
        't': version.timestampMs,
        'd': version.deviceId,
      });

  /// The topic control in [body], or null if it isn't a well-formed one.
  static TopicControl? tryDecode(String body) {
    if (!body.startsWith('{"_control":')) return null;
    final Map<String, Object?> json;
    try {
      json = jsonDecode(body) as Map<String, Object?>;
    } on FormatException {
      return null;
    }
    final timestampMs = json['t'];
    final deviceId = json['d'];
    if (timestampMs is! int || deviceId is! String) return null;
    final version = FieldVersion(timestampMs, deviceId);
    final topicId = json['topic'];
    switch (json['_control']) {
      case 'topic_upsert':
        final name = json['name'];
        final creator = json['by'];
        if (topicId is! String || name is! String || creator is! String) {
          return null;
        }
        return TopicUpsertControl(
          topicId: topicId,
          name: name,
          createdByAccountId: creator,
          archived: json['archived'] == true,
          version: version,
        );
      case 'topic_delete':
        if (topicId is! String) return null;
        return TopicDeleteControl(
          topicId: topicId,
          clientMsgIds: _strings(json['ids']),
          version: version,
        );
      case 'topic_sync_request':
        return TopicSyncRequestControl(version);
      case 'message_move':
        if (topicId != null && topicId is! String) return null;
        return MessageMoveControl(
          topicId: topicId as String?,
          clientMsgIds: _strings(json['ids']),
          version: version,
        );
    }
    return null;
  }

  static List<String> _strings(Object? value) =>
      value is List<Object?> ? value.whereType<String>().toList() : const [];
}

/// Asks the other side to send its topic list for this chat, because a message
/// or move named a topic the sender has no record of.
class TopicSyncRequestControl extends TopicControl {
  const TopicSyncRequestControl(super.version);

  @override
  Map<String, Object> toJson() => {'_control': 'topic_sync_request'};
}

/// Creates, renames or archives a topic.
class TopicUpsertControl extends TopicControl {
  const TopicUpsertControl({
    required this.topicId,
    required this.name,
    required this.createdByAccountId,
    required this.archived,
    required FieldVersion version,
  }) : super(version);

  final String topicId;
  final String name;
  final String createdByAccountId;
  final bool archived;

  @override
  Map<String, Object> toJson() => {
        '_control': 'topic_upsert',
        'topic': topicId,
        'name': name,
        'by': createdByAccountId,
        'archived': archived,
      };
}

/// Deletes a topic and the messages in it, for everyone.
class TopicDeleteControl extends TopicControl {
  const TopicDeleteControl({
    required this.topicId,
    required this.clientMsgIds,
    required FieldVersion version,
  }) : super(version);

  final String topicId;
  final List<String> clientMsgIds;

  @override
  Map<String, Object> toJson() => {
        '_control': 'topic_delete',
        'topic': topicId,
        'ids': clientMsgIds,
      };
}

/// Moves messages to a topic, or to General when [topicId] is null.
class MessageMoveControl extends TopicControl {
  const MessageMoveControl({
    required this.topicId,
    required this.clientMsgIds,
    required FieldVersion version,
  }) : super(version);

  final String? topicId;
  final List<String> clientMsgIds;

  @override
  Map<String, Object> toJson() => {
        '_control': 'message_move',
        if (topicId != null) 'topic': topicId!,
        'ids': clientMsgIds,
      };
}
