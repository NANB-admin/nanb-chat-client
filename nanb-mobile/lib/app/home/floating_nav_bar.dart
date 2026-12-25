import 'package:flutter/material.dart';

import '../../features/chat/models/home_tab.dart';
import '../design_tokens.dart';
import '../widgets/app_icon.dart';
import 'floating_nav_item.dart';
import 'profile_nav_avatar.dart';

/// The pill-shaped People / Chats / Profile bar.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final HomeTab selected;
  final ValueChanged<HomeTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Container(
          height: 72,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: t.border),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final tab in HomeTab.values)
                  Expanded(
                    child: FloatingNavItem(
                      label: switch (tab) {
                        HomeTab.people => 'People',
                        HomeTab.chats => 'Chats',
                        HomeTab.profile => 'Profile',
                      },
                      selected: tab == selected,
                      onTap: () => onSelected(tab),
                      icon: switch (tab) {
                        HomeTab.profile => const ProfileNavAvatar(),
                        _ => AppIcon(
                            tab == HomeTab.people ? 'users' : 'chats',
                            color: tab == selected ? t.accent : t.textMuted,
                          ),
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
