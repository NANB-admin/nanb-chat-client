import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/chat/conversations_notifier.dart';
import '../features/chat/models/conversation.dart';
import 'providers.dart';

/// The browser-tab title for [unread] unread messages: `Chat`, `(3) Chat`, or
/// `(99+) Chat`, so a new message is visible on the tab while it's in the
/// background.
String unreadTitle(int unread) {
  if (unread <= 0) return 'Chat';
  return '(${unread > 99 ? '99+' : unread}) Chat';
}

/// Unread messages across [conversations], not counting muted or blocked chats
/// (they must not flag the tab any more than they ring a phone).
int totalUnread(Iterable<Conversation> conversations) {
  var total = 0;
  for (final c in conversations) {
    if (c.muted || c.blocked) continue;
    total += c.unreadCount;
  }
  return total;
}

/// Keeps the browser tab title in step with the unread count (web only — the
/// caller mounts it behind `kIsWeb`).
///
/// It listens to the notifier DIRECTLY instead of rebuilding with it: a hidden
/// browser tab stops running animation frames, so a title set from `build`
/// only caught up when the tab was shown again — exactly when the count is no
/// longer needed. [SystemChrome.setApplicationSwitcherDescription] writes
/// `document.title` straight away, with no frame.
class WebUnreadTitle extends ConsumerStatefulWidget {
  const WebUnreadTitle({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WebUnreadTitle> createState() => _WebUnreadTitleState();
}

class _WebUnreadTitleState extends ConsumerState<WebUnreadTitle> {
  ConversationsNotifier? _notifier;
  int _shown = -1;

  @override
  void initState() {
    super.initState();
    _attach(ref.read(conversationsProvider));
  }

  void _attach(ConversationsNotifier notifier) {
    _notifier?.removeListener(_update);
    _notifier = notifier..addListener(_update);
    _update();
  }

  void _update() {
    final unread = totalUnread(_notifier!.conversationsUnsorted);
    if (unread == _shown) return;
    _shown = unread;
    SystemChrome.setApplicationSwitcherDescription(
      ApplicationSwitcherDescription(
        label: unreadTitle(unread),
        primaryColor: 0xFF5BAF7A,
      ),
    );
  }

  @override
  void dispose() {
    _notifier?.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A rebuilt provider (e.g. a transport change) hands over a fresh notifier.
    ref.listen<ConversationsNotifier>(conversationsProvider, (_, next) {
      _attach(next);
    });
    return widget.child;
  }
}
