import 'package:flutter/material.dart';

import '../../../../app/design_tokens.dart';
import '../../../../app/widgets/app_icon.dart';

/// The always-visible search box above the chat list.
class ChatSearchField extends StatelessWidget {
  const ChatSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    const size = TextStyle(
      fontSize: 16,
      height: 24 / 16,
      fontWeight: FontWeight.w500,
    );
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: t.borderStrong),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: size.copyWith(color: t.text),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: t.surface,
          hintText: 'Search',
          hintStyle: size.copyWith(color: t.textMuted),
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          enabledBorder: outline,
          focusedBorder: outline,
          prefixIcon: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: AppIcon('search', size: 16, color: t.textMuted),
          ),
          prefixIconConstraints: const BoxConstraints(),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: Icon(Icons.close, size: 18, color: t.textMuted),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
          suffixIconConstraints: const BoxConstraints(),
        ),
      ),
    );
  }
}
