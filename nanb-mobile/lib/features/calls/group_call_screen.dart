import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/design_tokens.dart';
import '../../app/group_call_provider.dart';
import '../../app/inter_style.dart';
import '../chat/widgets/nanb_avatar.dart';
import 'call_round_button.dart';
import 'group_call_controller.dart';
import 'models/group_call_participant.dart';
import 'models/group_call_session.dart';

/// Full-screen GROUP voice-call UI, driven by [GroupCallController] state:
/// the ring screen (accept / decline), then a roster of everyone in the call
/// with per-person link state, plus mute / speaker / leave.
class GroupCallScreen extends ConsumerStatefulWidget {
  const GroupCallScreen({super.key, required this.session});

  final GroupCallSession session;

  @override
  ConsumerState<GroupCallScreen> createState() => _GroupCallScreenState();
}

class _GroupCallScreenState extends ConsumerState<GroupCallScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _statusLine(GroupCallSession s) {
    switch (s.status) {
      case GroupCallStatus.incomingRinging:
        return s.callerName.isEmpty
            ? 'Incoming group call'
            : '${s.callerName} is calling the group';
      case GroupCallStatus.outgoingRinging:
        return 'Calling the group…';
      case GroupCallStatus.active:
        final at = s.connectedAt;
        if (at == null) return 'Connecting…';
        final secs = DateTime.now().toUtc().difference(at).inSeconds;
        return '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';
      case GroupCallStatus.ended:
        return 'Call ended';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final controller = ref.watch(groupCallControllerProvider);
    final s = widget.session;
    final name = s.groupName.isEmpty ? 'Group' : s.groupName;
    return Material(
      color: t.bg,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 40),
            NanbAvatar(name: name, size: 80),
            const SizedBox(height: 16),
            Text(name, style: interStyle(fontSize: 20, color: t.text)),
            const SizedBox(height: 8),
            Text(
              _statusLine(s),
              key: const ValueKey('group-call-status'),
              style: interStyle(
                  fontSize: 13, color: t.textMuted, letterSpacing: 0.5),
            ),
            const SizedBox(height: 24),
            Expanded(child: _Roster(t: t, participants: s.participants)),
            _controls(t, controller, s),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _controls(
      DesignTokens t, GroupCallController controller, GroupCallSession s) {
    switch (s.status) {
      case GroupCallStatus.incomingRinging:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            CallRoundButton(
              key: const ValueKey('group-call-decline'),
              icon: Icons.call_end,
              color: t.danger,
              label: 'Decline',
              onTap: controller.decline,
            ),
            CallRoundButton(
              key: const ValueKey('group-call-accept'),
              icon: Icons.call,
              color: const Color(0xFF2E9E5B),
              label: 'Join',
              onTap: controller.accept,
            ),
          ],
        );
      case GroupCallStatus.outgoingRinging:
        return Center(
          child: CallRoundButton(
            key: const ValueKey('group-call-end'),
            icon: Icons.call_end,
            color: t.danger,
            label: 'End',
            onTap: controller.hangup,
          ),
        );
      case GroupCallStatus.active:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            CallRoundButton(
              key: const ValueKey('group-call-mute'),
              icon: s.micMuted ? Icons.mic_off : Icons.mic,
              color: s.micMuted ? t.accent : t.surfaceAlt,
              iconColor: s.micMuted ? t.accentOn : t.text,
              label: s.micMuted ? 'Unmute' : 'Mute',
              onTap: () => controller.setMicMuted(!s.micMuted),
            ),
            CallRoundButton(
              key: const ValueKey('group-call-end'),
              icon: Icons.call_end,
              color: t.danger,
              label: 'Leave',
              onTap: controller.hangup,
            ),
            CallRoundButton(
              key: const ValueKey('group-call-speaker'),
              icon: s.speakerOn ? Icons.volume_up : Icons.volume_down,
              color: s.speakerOn ? t.accent : t.surfaceAlt,
              iconColor: s.speakerOn ? t.accentOn : t.text,
              label: 'Speaker',
              onTap: () => controller.setSpeakerOn(!s.speakerOn),
            ),
          ],
        );
      case GroupCallStatus.ended:
        return const SizedBox(height: 64);
    }
  }
}

class _Roster extends StatelessWidget {
  const _Roster({required this.t, required this.participants});

  final DesignTokens t;
  final List<GroupCallParticipant> participants;

  String _label(GroupCallPeerState s) {
    switch (s) {
      case GroupCallPeerState.connecting:
        return 'connecting…';
      case GroupCallPeerState.connected:
        return 'connected';
      case GroupCallPeerState.failed:
        return 'no audio';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (participants.isEmpty) return const SizedBox.shrink();
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      children: [
        for (final p in participants)
          Padding(
            key: ValueKey('group-call-peer-${p.deviceId}'),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                NanbAvatar(
                    name: p.username.isEmpty ? '?' : p.username, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(p.username.isEmpty ? 'Unknown' : p.username,
                      style: interStyle(fontSize: 14, color: t.text)),
                ),
                Text(_label(p.state),
                    style: interStyle(
                        fontSize: 11,
                        color: p.state == GroupCallPeerState.failed
                            ? t.danger
                            : t.textMuted)),
              ],
            ),
          ),
      ],
    );
  }
}
