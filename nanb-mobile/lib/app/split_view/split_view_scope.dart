import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../router.dart';

/// Tells descendants whether the app is currently showing the WhatsApp-style
/// two-pane layout (chat list on the left, open chat on the right), and which
/// conversation is open in the right pane.
///
/// Outside the split shell (mobile, narrow browser windows, the share picker)
/// there is no scope and [isSplit] reads as false, so the one-pane behaviour is
/// exactly what it was before.
class SplitViewScope extends InheritedWidget {
  const SplitViewScope({
    super.key,
    required this.isSplit,
    required this.selectedConversationId,
    required super.child,
  });

  final bool isSplit;
  final String? selectedConversationId;

  static SplitViewScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SplitViewScope>();

  static bool isSplitOf(BuildContext context) =>
      maybeOf(context)?.isSplit ?? false;

  static String? selectedIdOf(BuildContext context) =>
      maybeOf(context)?.selectedConversationId;

  /// Opens [conversationId]. In the two-pane layout it REPLACES the right pane
  /// (`go`) so picking chats doesn't stack a history of threads; in the
  /// one-pane layout it pushes, so Back returns to the list.
  static void openConversation(BuildContext context, String conversationId) {
    final location = Routes.chat.replaceFirst(':conversationId', conversationId);
    if (isSplitOf(context)) {
      context.go(location);
    } else {
      context.push(location);
    }
  }

  @override
  bool updateShouldNotify(SplitViewScope old) =>
      isSplit != old.isSplit ||
      selectedConversationId != old.selectedConversationId;
}
