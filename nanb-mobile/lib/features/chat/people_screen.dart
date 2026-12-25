import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/design_tokens.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/split_view/split_view_scope.dart';
import '../../app/widgets/app_icon.dart';
import 'services/contact_list.dart';
import 'widgets/chat_list/chat_list_notice.dart';
import 'widgets/chat_list/circle_action_button.dart';
import 'widgets/chat_list/screen_title.dart';
import 'widgets/people/contact_row.dart';

/// The user's 1:1 contacts; tapping one opens the chat.
class PeopleScreen extends ConsumerWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = DesignTokens.of(context);
    final notifier = ref.watch(conversationsProvider);
    final contacts = contactConversations(
      notifier.conversationsUnsorted,
      nameOf: notifier.displayNameFor,
    );
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  const Expanded(child: ScreenTitle('People')),
                  CircleActionButton(
                    tooltip: 'Add contact',
                    fill: t.accent,
                    icon: AppIcon('plus', size: 22, color: t.accentOn),
                    onPressed: () => context.push(Routes.newChat),
                  ),
                ],
              ),
            ),
            Expanded(
              child: contacts.isEmpty
                  ? const ChatListNotice('No contacts yet')
                  : ListView.builder(
                      itemCount: contacts.length,
                      itemBuilder: (context, i) {
                        final c = contacts[i];
                        return ContactRow(
                          name: notifier.displayNameFor(c),
                          avatar: notifier.peerAvatarDescriptor(c),
                          onTap: () =>
                              SplitViewScope.openConversation(context, c.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
