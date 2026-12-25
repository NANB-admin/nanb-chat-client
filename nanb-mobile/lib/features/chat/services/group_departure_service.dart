import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/crypto/crypto_bridge.dart';
import '../../../core/models/jwt_session.dart';
import '../models/conversation.dart';
import '../models/conversation_kind.dart';
import '../models/group_member.dart';
import '../models/pending_group_departure.dart';
import '../models/system_event.dart';
import 'group_admin_succession.dart';
import 'group_departure_store.dart';
import 'group_leaf_remover.dart';
import 'notifier_service_host.dart';

/// The remaining side of a group someone left. Every device drops the leaver
/// from its member list at once; exactly one then removes their MLS leaves.
/// Devices take turns, admins first: if the one ahead never does it, the next
/// does after [rankStep].
class GroupDepartureService {
  GroupDepartureService({
    required NotifierServiceHost host,
    required CryptoBridge crypto,
    required Future<JwtSession?> Function() session,
    required GroupDepartureStore store,
    required GroupLeafRemover remover,
    required Future<void> Function(String, SystemEvent) appendSystemEvent,
    required bool Function() isCatchingUp,
    required Duration Function() rankStep,
  })  : _host = host,
        _crypto = crypto,
        _session = session,
        _store = store,
        _remover = remover,
        _appendSystemEvent = appendSystemEvent,
        _isCatchingUp = isCatchingUp,
        _rankStep = rankStep;

  final NotifierServiceHost _host;
  final CryptoBridge _crypto;
  final Future<JwtSession?> Function() _session;
  final GroupDepartureStore _store;
  final GroupLeafRemover _remover;
  final Future<void> Function(String, SystemEvent) _appendSystemEvent;

  /// A backlog may already hold another device's removal Commit.
  final bool Function() _isCatchingUp;
  final Duration Function() _rankStep;

  Timer? _timer;
  bool _disposed = false;
  Future<void> _sweeping = Future<void>.value();

  /// A `group_leave` from [senderDeviceId], which MLS authenticated: it speaks
  /// only for that device's account. The caller holds the conversation's lock.
  Future<void> applyInbound({
    required String conversationId,
    required String senderDeviceId,
    required String myDeviceId,
  }) async {
    final convo = _host.conversation(conversationId);
    final session = await _session();
    if (convo == null || session == null) return;
    if (convo.kind != ConversationKind.group) return;
    final sender =
        convo.members.where((m) => m.deviceId == senderDeviceId).firstOrNull;
    final ownAccount = sender == null
        ? await _host.isMyDeviceWarm(senderDeviceId, myDeviceId)
        : sender.accountId == session.accountId;
    if (ownAccount) {
      // We left on another of our devices.
      await _host.disbandGroupLocally(conversationId);
      return;
    }
    if (sender == null) return;
    await _store.put(PendingGroupDeparture(
      conversationId: conversationId,
      accountId: sender.accountId,
      deviceIds: [
        for (final m in convo.members)
          if (m.accountId == sender.accountId) m.deviceId,
      ],
      seenAtMs: DateTime.now().millisecondsSinceEpoch,
    ));
    await _dropFromMembers(conversationId, sender.accountId);
    await _appendSystemEvent(
      conversationId,
      SystemEvent.memberRemoved(
        accountId: sender.accountId,
        username: sender.username,
        epoch: convo.mlsEpoch ?? 0,
        by: sender.username,
      ),
    );
    _arm(Duration.zero);
  }

  /// A `member_removed` notice, believed only from an admin's device. The
  /// Commit removing them has already arrived; it does not say who they were.
  /// The caller holds the conversation's lock.
  Future<void> applyRemoved(
    String conversationId,
    String senderDeviceId,
    String accountId,
  ) async {
    final convo = _host.conversation(conversationId);
    if (convo == null || !convo.isGroupAdminDevice(senderDeviceId)) return;
    // Our own removal is learned from the Commit itself.
    if (accountId == (await _session())?.accountId) return;
    await _store.remove(conversationId, accountId);
    await _dropFromMembers(conversationId, accountId);
  }

  Future<void> _dropFromMembers(String conversationId, String accountId) async {
    final convo = _host.conversation(conversationId);
    if (convo == null) return;
    final remaining = GroupAdminSuccession.ensureAdmin(
        convo.members.where((m) => m.accountId != accountId).toList());
    _host.setConversation(conversationId, convo.copyWith(members: remaining));
    await _host.db.upsertGroupMembers(conversationId, remaining);
    _host.notifyHost();
  }

  /// Removes whatever is due for this device to remove.
  Future<void> sweep() => _sweeping = _sweeping.then((_) => _sweepOnce());

  /// Removes [accountId]'s old leaves now, ahead of adding the account again.
  Future<void> settle(String conversationId, String accountId) async {
    for (final departure in await _store.load()) {
      if (!departure.isSameAs(conversationId, accountId)) continue;
      await _remove(departure);
    }
  }

  /// [accountId] is a member again: there is nothing left to remove.
  Future<void> forget(String conversationId, String accountId) =>
      _store.remove(conversationId, accountId);

  /// We are no longer in the group, so nothing there is ours to remove.
  Future<void> forgetGroup(String conversationId) =>
      _store.removeGroup(conversationId);

  Future<void> clear() => _store.clear();

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }

  Future<void> _sweepOnce() async {
    Duration? next;
    try {
      for (final departure in await _store.load()) {
        if (_disposed || _isCatchingUp()) return;
        final wait = await _waitFor(departure);
        if (wait == null) continue;
        if (wait > Duration.zero) {
          if (next == null || wait < next) next = wait;
          continue;
        }
        await _remove(departure);
      }
    } catch (e) {
      debugPrint('group departure sweep failed: $e');
    }
    if (next != null) _arm(next);
  }

  /// How long until it is this device's turn; null when it has no turn.
  Future<Duration?> _waitFor(PendingGroupDeparture departure) async {
    final convo = _host.conversation(departure.conversationId);
    final session = await _session();
    if (convo == null || session == null) return null;
    final rank = _turnOrder(convo, departure)
        .indexWhere((m) => m.deviceId == session.deviceId);
    if (rank < 0) return null;
    final due = DateTime.fromMillisecondsSinceEpoch(departure.seenAtMs)
        .add(_rankStep() * rank);
    return due.difference(DateTime.now());
  }

  static List<GroupMember> _turnOrder(
          Conversation convo, PendingGroupDeparture departure) =>
      convo.members
          .where((m) => m.accountId != departure.accountId)
          .toList()
        ..sort((a, b) => a.isAdmin == b.isAdmin
            ? a.deviceId.compareTo(b.deviceId)
            : (a.isAdmin ? -1 : 1));

  Future<void> _remove(PendingGroupDeparture departure) =>
      _host.runLocked(departure.conversationId, () async {
        final convo = _host.conversation(departure.conversationId);
        final session = await _session();
        if (convo == null || session == null) return;
        try {
          final leaves =
              await _crypto.groupMemberDeviceIds(departure.conversationId);
          final present = departure.deviceIds.where(leaves.contains).toList();
          if (present.isNotEmpty) {
            await _remover.remove(
              conversationId: departure.conversationId,
              deviceIds: present,
              recipients: [
                for (final m in _turnOrder(convo, departure))
                  if (m.deviceId != session.deviceId) (m.accountId, m.deviceId),
              ],
            );
            await _saveEpoch(departure.conversationId);
          }
          await _store.remove(departure.conversationId, departure.accountId);
        } catch (e) {
          // Kept, so the next sweep tries again.
          debugPrint(
              'group departure on ${departure.conversationId} failed: $e');
        }
      });

  Future<void> _saveEpoch(String conversationId) async {
    final epoch = await _crypto.currentEpoch(conversationId);
    final convo = _host.conversation(conversationId);
    if (convo == null) return;
    _host.setConversation(conversationId, convo.copyWith(mlsEpoch: epoch));
    await _host.db
        .updateConversationGroupFields(conversationId, mlsEpoch: epoch);
    _host.notifyHost();
  }

  void _arm(Duration delay) {
    if (_disposed) return;
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(sweep()));
  }
}
