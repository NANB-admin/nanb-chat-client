import 'package:flutter/material.dart';

import 'models/chat_message.dart';
import 'models/topic.dart';
import 'models/topic_view.dart';
import 'thread_topics_controller.dart';
import 'widgets/topic_name_dialog.dart';

/// The dialogs and sheets behind a thread's topic buttons.
class ThreadTopicActions {
  const ThreadTopicActions(this._topics);

  final ThreadTopicsController _topics;

  /// Creates a topic and opens it.
  Future<void> create(BuildContext context) async {
    final topic = await _newTopic(context);
    if (topic != null) _topics.open(TopicView.of(topic.id));
  }

  /// Asks where [messages] should go and moves them there.
  Future<void> move(BuildContext context, List<ChatMessage> messages) async {
    final current = messages.map((m) => m.topicId).toSet();
    final target = await showModalBottomSheet<TopicView>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Move to')),
            if (!(current.length == 1 && current.single == null))
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline),
                title: const Text('General'),
                onTap: () => Navigator.pop(sheet, TopicView.general),
              ),
            for (final t in _topics.topics)
              if (!t.archived &&
                  !(current.length == 1 && current.single == t.id))
                ListTile(
                  leading: const Icon(Icons.tag),
                  title: Text(t.name),
                  onTap: () => Navigator.pop(sheet, TopicView.of(t.id)),
                ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('New topic'),
              // All is not a place to move to, so it stands for "make one".
              onTap: () => Navigator.pop(sheet, const TopicView.all()),
            ),
          ],
        ),
      ),
    );
    if (target == null || !context.mounted) return;
    var topicId = target.topicId;
    if (target.isAll) {
      final created = await _newTopic(context);
      if (created == null) return;
      topicId = created.id;
    }
    _topics.clearSelection();
    await _topics.service.move(_topics.conversationId, messages, topicId);
  }

  /// Rename, archive or delete [topic].
  Future<void> manage(BuildContext context, Topic topic) async {
    final id = _topics.conversationId;
    final canDelete = await _topics.service.canDelete(id, topic.id);
    if (!context.mounted) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(topic.name)),
            if (topic.archived)
              ListTile(
                leading: const Icon(Icons.visibility_outlined),
                title: const Text('Open'),
                onTap: () => Navigator.pop(sheet, 'open'),
              ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename'),
              onTap: () => Navigator.pop(sheet, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(topic.archived ? 'Unarchive' : 'Archive'),
              onTap: () => Navigator.pop(sheet, 'archive'),
            ),
            if (canDelete)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete topic'),
                onTap: () => Navigator.pop(sheet, 'delete'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case 'open':
        _topics.open(TopicView.of(topic.id));
      case 'rename':
        final name =
            await showTopicNameDialog(context, initial: topic.name);
        if (name != null) {
          await _topics.service.rename(id, topic.id, name);
        }
      case 'archive':
        await _topics.service.setArchived(id, topic.id, !topic.archived);
        if (!topic.archived && _topics.view.topicId == topic.id) {
          _topics.open(const TopicView.all());
        }
      case 'delete':
        await _delete(context, topic);
    }
  }

  Future<void> _delete(BuildContext context, Topic topic) async {
    final id = _topics.conversationId;
    final count = await _topics.service.messageCount(id, topic.id);
    if (!context.mounted) return;
    final what = count == 1 ? 'its 1 message' : 'its $count messages';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Delete "${topic.name}"?'),
        content: Text('This deletes the topic and $what for everyone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (_topics.view.topicId == topic.id) {
      _topics.open(const TopicView.all());
    }
    await _topics.service.delete(id, topic.id);
  }

  Future<Topic?> _newTopic(BuildContext context) async {
    final name = await showTopicNameDialog(context);
    if (name == null) return null;
    return _topics.service.create(_topics.conversationId, name);
  }
}
