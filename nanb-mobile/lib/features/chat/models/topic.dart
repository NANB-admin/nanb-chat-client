import 'package:flutter/foundation.dart';

import 'field_version.dart';

/// A named topic inside one chat. General is not a [Topic]: a message with no
/// topic id is in General.
///
/// A deleted topic is kept as a tombstone ([deleted]) so that a message or a
/// stale update arriving late cannot bring it back.
@immutable
class Topic {
  const Topic({
    required this.id,
    required this.conversationId,
    required this.name,
    required this.createdByAccountId,
    required this.version,
    this.archived = false,
    this.deleted = false,
  });

  final String id;
  final String conversationId;
  final String name;
  final String createdByAccountId;

  /// Last-writer-wins version of [name] and [archived].
  final FieldVersion version;
  final bool archived;
  final bool deleted;

  Topic copyWith({
    String? name,
    FieldVersion? version,
    bool? archived,
    bool? deleted,
  }) =>
      Topic(
        id: id,
        conversationId: conversationId,
        name: name ?? this.name,
        createdByAccountId: createdByAccountId,
        version: version ?? this.version,
        archived: archived ?? this.archived,
        deleted: deleted ?? this.deleted,
      );

  @override
  bool operator ==(Object other) =>
      other is Topic &&
      other.id == id &&
      other.conversationId == conversationId &&
      other.name == name &&
      other.createdByAccountId == createdByAccountId &&
      other.version == version &&
      other.archived == archived &&
      other.deleted == deleted;

  @override
  int get hashCode => Object.hash(id, conversationId, name, createdByAccountId,
      version, archived, deleted);
}
