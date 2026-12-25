import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../chat/models/own_device_sync_progress.dart';

/// "Moving your chats to the new device" with a progress bar, while this device
/// hands its conversations to a freshly linked one. Only this device can do the
/// hand-off, and it pauses when the app is put away, so the user is asked to
/// keep it open. Renders nothing when no hand-off is running.
class OwnDeviceSyncBanner extends StatelessWidget {
  const OwnDeviceSyncBanner({super.key, required this.progress});

  final ValueListenable<OwnDeviceSyncProgress?> progress;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<OwnDeviceSyncProgress?>(
      valueListenable: progress,
      builder: (context, p, _) {
        if (p == null) return const SizedBox.shrink();
        final t = DesignTokens.of(context);
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: t.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Moving your chats to the new device',
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600, color: t.text),
              ),
              const SizedBox(height: 4),
              Text(
                'Keep this app open until it finishes.',
                style: TextStyle(fontSize: 12, color: t.textMuted, height: 1.4),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: p.fraction,
                color: t.accent,
                backgroundColor: t.sunken,
              ),
            ],
          ),
        );
      },
    );
  }
}
