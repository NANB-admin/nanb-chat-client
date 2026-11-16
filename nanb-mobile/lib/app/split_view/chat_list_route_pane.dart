import 'package:flutter/material.dart';

import '../../features/chat/chat_list_screen.dart';
import 'empty_detail_pane.dart';
import 'split_view_scope.dart';

/// What the `/chat-list` route shows. One pane: the list itself. Two panes: the
/// list already lives permanently on the left, so the right pane shows the
/// "select a chat" placeholder instead of a second copy of the list.
class ChatListRoutePane extends StatelessWidget {
  const ChatListRoutePane({super.key});

  @override
  Widget build(BuildContext context) {
    if (SplitViewScope.isSplitOf(context)) return const EmptyDetailPane();
    return const ChatListScreen();
  }
}
