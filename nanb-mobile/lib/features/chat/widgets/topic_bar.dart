import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../models/topic.dart';
import '../models/topic_view.dart';
import 'create_topic_button.dart';
import 'topic_chip.dart';

/// The row under the chat's title that switches between All, General and the
/// chat's topics. Long-press (or right-click) a topic to manage it.
class TopicBar extends StatelessWidget {
  const TopicBar({
    super.key,
    required this.view,
    required this.topics,
    required this.unreadOf,
    required this.onOpen,
    required this.onCreate,
    required this.onManage,
  });

  final TopicView view;
  final List<Topic> topics;
  final int Function(String? topicId) unreadOf;
  final ValueChanged<TopicView> onOpen;
  final VoidCallback onCreate;
  final ValueChanged<Topic> onManage;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final archived = topics.where((topic) => topic.archived).toList();
    return Container(
      height: 45,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Stack(
              children: [
                ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(left: 16, right: 32),
                  children: [
                    _chip('All', const TopicView.all()),
                    _chip('General', TopicView.general,
                        unread: unreadOf(null)),
                    for (final topic in topics)
                      if (!topic.archived || view.topicId == topic.id)
                        GestureDetector(
                          onLongPress: () => onManage(topic),
                          onSecondaryTap: () => onManage(topic),
                          child: _chip(topic.name, TopicView.of(topic.id),
                              unread: unreadOf(topic.id)),
                        ),
                    if (archived.isNotEmpty)
                      PopupMenuButton<Topic>(
                        tooltip: 'Archived topics',
                        icon: Icon(Icons.inventory_2_outlined,
                            size: 18, color: t.textMuted),
                        onSelected: onManage,
                        itemBuilder: (_) => [
                          for (final topic in archived)
                            PopupMenuItem(
                                value: topic, child: Text(topic.name)),
                        ],
                      ),
                  ],
                ),
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: 32,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [t.bg.withValues(alpha: 0), t.bg],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: CreateTopicButton(onPressed: onCreate),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, TopicView target, {int unread = 0}) => Padding(
        padding: const EdgeInsets.only(right: 5),
        child: Center(
          child: TopicChip(
            label: label,
            selected: view == target,
            unread: unread,
            onTap: () => onOpen(target),
          ),
        ),
      );
}
