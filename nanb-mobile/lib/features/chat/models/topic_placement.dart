import 'package:flutter/foundation.dart';

import 'field_version.dart';

/// Which topic a message is in, and the version of the change that put it
/// there. [version] is null until the message has been moved.
@immutable
class TopicPlacement {
  const TopicPlacement(this.topicId, [this.version]);

  static const general = TopicPlacement(null);

  /// Null means General.
  final String? topicId;
  final FieldVersion? version;

  @override
  bool operator ==(Object other) =>
      other is TopicPlacement &&
      other.topicId == topicId &&
      other.version == version;

  @override
  int get hashCode => Object.hash(topicId, version);
}
