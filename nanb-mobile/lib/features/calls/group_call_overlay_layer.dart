import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/group_call_provider.dart';
import '../../core/platform/call_foreground_service.dart';
import '../../core/platform/call_window.dart';
import 'call_tones.dart';
import 'group_call_screen.dart';
import 'models/group_call_session.dart';

/// Overlay layer for GROUP calls, stacked above the app by `CallOverlay`:
/// shows [GroupCallScreen] while a group call is live (and for a beat after it
/// ends) and owns the side effects a call needs — ring tones, the screen
/// wake / over-keyguard window, and the background foreground service.
class GroupCallOverlayLayer extends ConsumerStatefulWidget {
  const GroupCallOverlayLayer({super.key});

  @override
  ConsumerState<GroupCallOverlayLayer> createState() =>
      _GroupCallOverlayLayerState();
}

class _GroupCallOverlayLayerState extends ConsumerState<GroupCallOverlayLayer> {
  Timer? _dismissTimer;
  final CallTones _tones = CallTones();

  @override
  void dispose() {
    _dismissTimer?.cancel();
    unawaited(_tones.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<GroupCallStatus?>(
      groupCallControllerProvider.select((c) => c.current?.status),
      (prev, next) {
        switch (next) {
          case GroupCallStatus.outgoingRinging:
            unawaited(_tones.startRingback());
          case GroupCallStatus.incomingRinging:
            unawaited(_tones.startRingtone());
          case GroupCallStatus.active:
          case GroupCallStatus.ended:
          case null:
            unawaited(_tones.stop());
        }
        final live = next != null && next != GroupCallStatus.ended;
        final wasLive = prev != null && prev != GroupCallStatus.ended;
        if (live != wasLive) {
          unawaited(live ? CallWindow.engage() : CallWindow.release());
          unawaited(live
              ? CallForegroundService.start()
              : CallForegroundService.stop());
        }
        if (live && !wasLive) FocusManager.instance.primaryFocus?.unfocus();
        if (next == GroupCallStatus.ended && _dismissTimer == null) {
          _dismissTimer = Timer(const Duration(milliseconds: 1400), () {
            _dismissTimer = null;
            if (mounted) ref.read(groupCallControllerProvider).dismiss();
          });
        }
      },
    );
    final session =
        ref.watch(groupCallControllerProvider.select((c) => c.current));
    if (session == null) return const SizedBox.shrink();
    return Positioned.fill(
      child: GroupCallScreen(key: ValueKey(session.callId), session: session),
    );
  }
}
