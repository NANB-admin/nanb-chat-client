import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/chat/chat_list_screen.dart';
import '../../features/chat/models/home_tab.dart';
import '../../features/chat/people_screen.dart';
import '../design_tokens.dart';
import '../router.dart';
import 'floating_nav_bar.dart';

/// The signed-in home: the chat list or the People list above the floating
/// navigation. In the two-pane layout the whole of it is the left pane.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeTab _tab = HomeTab.chats;

  void _select(HomeTab tab) {
    // Profile is the existing settings hub, opened over the current tab.
    if (tab == HomeTab.profile) {
      context.push(Routes.settings);
      return;
    }
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back from People returns to the chats rather than leaving the app.
      canPop: _tab == HomeTab.chats,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = HomeTab.chats);
      },
      child: Scaffold(
        backgroundColor: DesignTokens.of(context).bg,
        body: IndexedStack(
          index: _tab == HomeTab.people ? 1 : 0,
          children: [
            // Stays alive behind People: it owns the connection.
            const ChatListScreen(),
            _tab == HomeTab.people
                ? const PeopleScreen()
                : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: FloatingNavBar(selected: _tab, onSelected: _select),
      ),
    );
  }
}
