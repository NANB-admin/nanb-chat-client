import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/calls/call_id.dart';
import '../features/calls/group_call_controller.dart';
import '../features/calls/models/call_session.dart';
import '../features/calls/models/call_signal.dart';
import '../features/calls/notifier_group_call_transport.dart';
import '../features/calls/turn_credentials_loader.dart';
import '../features/calls/webrtc_group_call_media_engine.dart';
import '../features/chat/conversations_notifier.dart';
import 'providers.dart';

/// The GROUP voice-call state machine, wired to the app (see
/// [GroupCallController]). Like [callControllerProvider] it must NOT rebuild
/// mid-call, so the conversations notifier is resolved lazily on each use and
/// never watched.
final ChangeNotifierProvider<GroupCallController> groupCallControllerProvider =
    ChangeNotifierProvider<GroupCallController>((ref) {
  ConversationsNotifier liveNotifier() =>
      ref.read(conversationsProvider.notifier);
  final sessions = ref.read(sessionRepositoryProvider);
  final turnCredentialsCache = ref.read(turnCredentialsCacheProvider);

  var selfDeviceId = '';
  var selfAccountId = '';
  void refreshSelf() {
    unawaited(sessions.current().then((s) {
      if (s != null) {
        selfDeviceId = s.deviceId;
        selfAccountId = s.accountId;
      }
    }));
  }

  refreshSelf();

  return GroupCallController(
    engineFactory: () => WebrtcGroupCallMediaEngine(
      iceConfigLoader: () => loadCallIceConfig(
        () => turnCredentialsCache.get(
          () => ref.read(apiClientProvider).fetchTurnCredentials(),
        ),
      ),
    ),
    transport: NotifierGroupCallTransport(notifier: liveNotifier),
    canCall: (id) => liveNotifier().isGroupCallable(id),
    membersOf: (id) => liveNotifier().byId(id)?.members ?? const [],
    groupName: (id) => liveNotifier().byId(id)?.groupName ?? 'Group',
    selfDeviceId: () {
      if (selfDeviceId.isEmpty) refreshSelf();
      return selfDeviceId;
    },
    selfAccountId: () {
      if (selfAccountId.isEmpty) refreshSelf();
      return selfAccountId;
    },
    generateCallId: newCallId,
    otherCallBusy: () => ref.read(callControllerProvider).isBusy,
    onCallEnded: (ended) {
      // Answered on another of our devices: that device logs the call.
      if (ended.connectedAt == null &&
          ended.endReason == CallEndReason.answeredElsewhere) {
        return;
      }
      final outgoing = ended.direction == CallDirection.outgoing;
      final String outcome;
      int? duration;
      if (ended.connectedAt != null) {
        outcome = 'completed';
        duration =
            DateTime.now().toUtc().difference(ended.connectedAt!).inSeconds;
      } else {
        switch (ended.endReason) {
          case CallEndReason.declined:
          case CallEndReason.busy:
            outcome = 'declined';
          case CallEndReason.failed:
            outcome = 'failed';
          case CallEndReason.missed:
            outcome = 'missed';
          case CallEndReason.hangup:
          case CallEndReason.cancelled:
          case CallEndReason.answeredElsewhere:
          case null:
            outcome = outgoing ? 'cancelled' : 'missed';
        }
      }
      unawaited(liveNotifier().appendCallLog(
        conversationId: ended.conversationId,
        outgoing: outgoing,
        outcome: outcome,
        durationSeconds: duration,
      ));
    },
  );
});

/// Routes an inbound call [signal] for a group conversation to the group call
/// controller. Called by the 1:1 signal binding in [callControllerProvider].
void routeGroupCallSignal(
  Ref ref,
  String conversationId,
  CallSignal signal,
  String senderDeviceId,
) {
  unawaited(ref.read(groupCallControllerProvider).handleSignal(
        signal,
        fromDeviceId: senderDeviceId,
        conversationId: conversationId,
      ));
}
