import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/inter_style.dart';

/// The restore screen's "what happens to my other devices?" choice.
///
/// The server keeps no chat history — it lives only on devices — so recovering
/// onto a new phone while another device is still signed in is the one moment
/// the history can follow the account: that device sends it over. Revoking the
/// other devices (the lost / stolen phone case) forfeits that, so the user picks
/// explicitly rather than losing chats by default.
class RestoreDevicesChoice extends StatelessWidget {
  const RestoreDevicesChoice({
    super.key,
    required this.keepOtherDevices,
    required this.onChanged,
  });

  final bool keepOtherDevices;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Option(
          key: const ValueKey('restore-keep-devices'),
          t: t,
          selected: keepOtherDevices,
          title: 'Keep my other devices',
          body: 'Adds this phone alongside them. A device that is still signed '
              'in sends over your chats.',
          onTap: () => onChanged(true),
        ),
        const SizedBox(height: 8),
        _Option(
          key: const ValueKey('restore-replace-devices'),
          t: t,
          selected: !keepOtherDevices,
          title: 'Replace all other devices',
          body: 'Signs every other device out and erases its data. Choose this '
              'if a device was lost or stolen. Your chats will NOT come over.',
          onTap: () => onChanged(false),
        ),
      ],
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.t,
    required this.selected,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final DesignTokens t;
  final bool selected;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: selected ? t.accent : t.borderStrong,
              width: selected ? 1.5 : 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 10),
              child: Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 18,
                color: selected ? t.accent : t.textMuted,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: interStyle(fontSize: 13, color: t.text)),
                  const SizedBox(height: 4),
                  Text(body,
                      style: TextStyle(
                          fontSize: 12, color: t.textMuted, height: 1.45)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
