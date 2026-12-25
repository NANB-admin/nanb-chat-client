import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/models/api_error.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/ws_client.dart';
import '../models/pending_fanout_leg.dart';
import 'pending_fanout_store.dart';

/// Keeps re-submitting ONE recipient device's copy of a fanned-out message that
/// failed, after the send as a whole already succeeded.
///
/// A fan-out counts as sent once any device accepts it, so a copy that timed out
/// or lost its socket was simply gone for that one device: a message seen on
/// one of a user's devices and missing on another. Each attempt first asks
/// [FanoutLegRefresher] what to send now, since the original bytes may be out of
/// reach by then, or the message gone. If the first attempt did land after all,
/// the receiver drops the second copy by its client message id.
///
/// With a [PendingFanoutStore] the copy is written down first, so one that the
/// backoff can't deliver (or that the app is closed on) goes out on [drain].
class FanoutLegRetry {
  FanoutLegRetry({
    required Future<SubmitMessageResult> Function(SubmitMessagePayload) submit,
    List<Duration> delays = defaultDelays,
    Future<void> Function(Duration)? sleep,
    PendingFanoutStore? store,
    Future<SubmitMessagePayload?> Function(PendingFanoutLeg)? refresh,
    DateTime Function() now = DateTime.now,
  })  : _submit = submit,
        _refresh = refresh,
        _now = now,
        _delays = delays,
        _sleep = sleep ?? Future<void>.delayed,
        _store = store;

  static const List<Duration> defaultDelays = [
    Duration(seconds: 3),
    Duration(seconds: 15),
    Duration(minutes: 1),
  ];

  final Future<SubmitMessageResult> Function(SubmitMessagePayload) _submit;
  final List<Duration> _delays;
  final Future<void> Function(Duration) _sleep;
  final PendingFanoutStore? _store;

  /// What to send for a copy now; null means it must not be sent at all.
  final Future<SubmitMessagePayload?> Function(PendingFanoutLeg)? _refresh;
  final DateTime Function() _now;

  /// Stored copies a [retry] is working on, which [drain] must leave alone.
  final Set<String> _inFlight = {};
  bool _draining = false;

  /// Whether [error] leaves the copy undelivered for a reason a later attempt
  /// can fix. A server that saw the request and refused it on its merits (device
  /// gone, too large) would only refuse it again; a rate limit, a full mailbox,
  /// a server fault or an expired token all pass.
  static bool isRetryable(Object error) {
    if (error is WsSendException) {
      return switch (error.code) {
        'internal' || 'mailbox_full' => true,
        'forbidden' => error.message == 'rate limited',
        'unauthorized' => error.message == 'token expired',
        _ => false,
      };
    }
    if (error is ApiError) {
      final status = error.statusCode;
      return status == null || status == 429 || status >= 500;
    }
    return true;
  }

  /// Writes [payload] down before it is retried. Pass the result to [retry].
  Future<PendingFanoutLeg> hold(
    SubmitMessagePayload payload, {
    String? clientMsgId,
    String? envelopeId,
  }) async {
    final id = await _store?.add(payload,
        clientMsgId: clientMsgId, envelopeId: envelopeId);
    if (id != null) _inFlight.add(id);
    return PendingFanoutLeg(
      id: id ?? '',
      createdAtMs: _now().millisecondsSinceEpoch,
      payload: payload,
      clientMsgId: clientMsgId,
      envelopeId: envelopeId,
    );
  }

  /// Writes every one of [payloads] down, before any is sent.
  Future<List<PendingFanoutLeg>> holdAll(
          List<SubmitMessagePayload> payloads) async =>
      [for (final payload in payloads) await hold(payload)];

  /// Sends copies from [holdAll]: each device's in order, the devices side by
  /// side. Returns after the first attempt; what failed keeps retrying.
  Future<void> sendHeld(List<PendingFanoutLeg> legs) async {
    final byDevice = <String, List<PendingFanoutLeg>>{};
    for (final leg in legs) {
      byDevice.putIfAbsent(leg.payload.recipientDeviceId, () => []).add(leg);
    }
    await Future.wait(byDevice.values.map(_sendInOrder));
  }

  Future<void> _sendInOrder(List<PendingFanoutLeg> legs) async {
    for (var i = 0; i < legs.length; i++) {
      final leg = legs[i];
      try {
        await _send(leg);
      } catch (e) {
        if (isRetryable(e)) {
          // The later ones wait, so they cannot overtake this one.
          for (final later in legs.skip(i + 1)) {
            _inFlight.remove(later.id);
          }
          unawaited(retry(leg.payload, held: leg));
          return;
        }
        debugPrint('send to ${leg.payload.recipientDeviceId} refused: $e');
      }
      await _forget(leg.id);
      _inFlight.remove(leg.id);
    }
  }

  /// Retries [payload] on the backoff until it is accepted or the attempts run
  /// out. Never throws. Returns whether it was eventually delivered.
  Future<bool> retry(SubmitMessagePayload payload,
      {PendingFanoutLeg? held}) async {
    final leg = held ?? await hold(payload);
    try {
      for (final delay in _delays) {
        await _sleep(delay);
        try {
          final sent = await _send(leg);
          await _forget(leg.id);
          return sent;
        } catch (e) {
          if (!isRetryable(e)) {
            debugPrint(
                'fanout retry to ${payload.recipientDeviceId} refused: $e');
            await _forget(leg.id);
            return false;
          }
        }
      }
      debugPrint('fanout retry to ${payload.recipientDeviceId} gave up');
      return false;
    } finally {
      _inFlight.remove(leg.id);
    }
  }

  /// Submits each stored copy once, oldest first. A device whose copy can't go
  /// yet keeps its later copies too, so they stay in order.
  Future<void> drain() async {
    final store = _store;
    if (store == null || _draining) return;
    _draining = true;
    try {
      final stuck = <String>{};
      for (final leg in await store.load()) {
        final device = leg.payload.recipientDeviceId;
        if (_inFlight.contains(leg.id) || stuck.contains(device)) continue;
        try {
          await _send(leg);
          await store.remove(leg.id);
        } catch (e) {
          if (isRetryable(e)) {
            stuck.add(device);
          } else {
            await store.remove(leg.id);
          }
        }
      }
    } finally {
      _draining = false;
    }
  }

  /// Submits [leg] as it stands now. False when there is nothing left to send.
  Future<bool> _send(PendingFanoutLeg leg) async {
    final refresh = _refresh;
    final payload = refresh == null ? leg.payload : await refresh(leg);
    if (payload == null) return false;
    await _submit(payload);
    return true;
  }

  Future<void> _forget(String id) async {
    if (id.isNotEmpty) await _store?.remove(id);
  }
}
