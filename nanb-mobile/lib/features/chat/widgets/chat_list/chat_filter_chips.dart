import 'package:flutter/material.dart';

import '../../models/chat_list_filter.dart';
import 'chat_filter_chip.dart';

/// The All / Unread / Groups filter row.
class ChatFilterChips extends StatelessWidget {
  const ChatFilterChips({
    super.key,
    required this.selected,
    required this.unreadChats,
    required this.onSelected,
  });

  final ChatListFilter selected;

  /// Number of chats with unread messages, badged on "Unread".
  final int unreadChats;
  final ValueChanged<ChatListFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        spacing: 5,
        children: [
          for (final filter in ChatListFilter.values)
            ChatFilterChip(
              label: switch (filter) {
                ChatListFilter.all => 'All',
                ChatListFilter.unread => 'Unread',
                ChatListFilter.groups => 'Groups',
              },
              selected: filter == selected,
              count: filter == ChatListFilter.unread ? unreadChats : 0,
              onTap: () => onSelected(filter),
            ),
        ],
      ),
    );
  }
}
