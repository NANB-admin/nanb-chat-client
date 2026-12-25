import '../models/conversation.dart';
import '../models/conversation_kind.dart';
import '../models/topic.dart';

/// Who may delete a topic: either person in a 1:1; in a group only the topic's
/// creator or an admin, and a creator who is not an admin only while every
/// message in it is their own.
abstract final class TopicPermissions {
  static bool canDelete(
    Conversation conversation,
    Topic topic, {
    required String accountId,
    required String deviceId,
  }) =>
      accountId == topic.createdByAccountId ||
      canDeleteOthersMessages(conversation, deviceId: deviceId);

  /// Whether a topic delete from [deviceId] may remove messages written by
  /// other people.
  static bool canDeleteOthersMessages(
    Conversation conversation, {
    required String deviceId,
  }) =>
      conversation.kind != ConversationKind.group ||
      conversation.isGroupAdminDevice(deviceId);
}
