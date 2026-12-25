import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import 'widgets/background_receipt_row.dart';
import 'widgets/push_status_card.dart';
import 'widgets/settings_scaffold.dart';

/// Read-only view of whether a notification can reach this device right now.
/// The one control that turns push on or off is Settings → Privacy → "Google
/// push (FCM)"; this screen explains the current state and offers a repair.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    return SettingsScaffold(
      title: 'Notifications',
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
            child: Text(
              'Notifications never carry message content — Chat wakes you, then '
              'decrypts on this device when you open it. Push is switched on or '
              'off in Settings → Privacy → Google push (FCM).',
              style: TextStyle(fontSize: 12, color: t.textMuted, height: 1.5),
            ),
          ),
          const PushStatusCard(),
          const BackgroundReceiptRow(),
        ],
      ),
    );
  }
}
