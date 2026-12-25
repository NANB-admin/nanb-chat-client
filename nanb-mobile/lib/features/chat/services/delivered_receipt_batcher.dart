import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/pending_delivered_receipt.dart';
import 'delivered_receipt_watermark_store.dart';

/// Coalesces `delivered` receipts into ONE send per conversation.
///
/// A receipt is a full E2EE submit (seal + network, retried for up to ~19 s)
/// that takes the conversation's FIFO lock. Sending one per inbound message
/// meant a catch-up of N messages in a chat queued N sends on that chat's lock,
/// each holding up the next message behind it. Now:
///
/// * while [hold] is in force (a catch-up drain), receipts only collect; the
///   last [release] sends one receipt per conversation;
/// * outside a drain, a lone receipt goes out at once (leading edge), and
///   anything arriving while that conversation's receipt is in flight or within
///   [window] of it waits and leaves together;
/// * sends are detached and serialized per conversation, so a slow or failing
///   receipt never blocks message processing and never races its own successor.
///
/// A success advances the conversation's [DeliveredReceiptWatermarkStore]
/// watermark (capped below anything still owed), so reconnect only re-confirms
/// what never went out. A failure is kept as owed and is NOT retried here — the
/// next reconnect's re-confirm resends it.
class DeliveredReceiptBatcher {
  DeliveredReceiptBatcher({
    required Future<void> Function(String conversationId, List<String> ids)
        send,
    required DeliveredReceiptWatermarkStore watermarks,
    this.window = const Duration(milliseconds: 250),
    this.maxMessagesPerReceipt = 100,
  })  : _send = send,
        _watermarks = watermarks;

  /// Submits one receipt naming [ids]; throws when it could not be delivered.
  final Future<void> Function(String conversationId, List<String> ids) _send;
  final DeliveredReceiptWatermarkStore _watermarks;

  /// How long after a send further receipts for that conversation wait.
  final Duration window;

  /// Bounds one receipt's size; a larger backlog leaves in several receipts.
  final int maxMessagesPerReceipt;

  final Map<String, List<PendingDeliveredReceipt>> _pending = {};
  final Map<String, List<PendingDeliveredReceipt>> _inFlight = {};
  final Map<String, List<PendingDeliveredReceipt>> _failed = {};
  final Map<String, Timer> _windows = {};

  /// Conversations whose locally-held unconfirmed messages were queued this
  /// process (see [seed]). Until then a success must not move the
  /// watermark: a message received before a kill and never confirmed sits
  /// above the stored watermark, and moving past it would lose it for good.
  final Set<String> _seeded = {};
  int _holds = 0;

  /// Queues [receipts] for [conversationId]. A message already queued or in
  /// flight is skipped; one whose receipt failed is queued again.
  void add(String conversationId, List<PendingDeliveredReceipt> receipts) {
    if (receipts.isEmpty) return;
    final pending = _pending.putIfAbsent(conversationId, () => []);
    final inFlight = _inFlight[conversationId] ?? const [];
    final failed = _failed[conversationId];
    for (final r in receipts) {
      bool same(PendingDeliveredReceipt p) => p.envelopeId == r.envelopeId;
      if (pending.any(same) || inFlight.any(same)) continue;
      failed?.removeWhere(same);
      pending.add(r);
    }
    _maybeSend(conversationId);
  }

  /// Queues [unconfirmed] — EVERY message of [conversationId] held locally
  /// that is still owed a receipt (the re-confirm set) — and from then on lets
  /// a success advance the conversation's watermark. Earlier failures not in
  /// [unconfirmed] are given up, so they can't pin the watermark forever.
  void seed(String conversationId, List<PendingDeliveredReceipt> unconfirmed) {
    _failed.remove(conversationId);
    _seeded.add(conversationId);
    add(conversationId, unconfirmed);
  }

  /// Holds every receipt until the matching [release] (nests).
  void hold() => _holds++;

  /// Ends one [hold]; the last one sends what collected meanwhile.
  void release() {
    if (_holds == 0) return;
    _holds--;
    if (_holds > 0) return;
    for (final id in _pending.keys.toList()) {
      _maybeSend(id);
    }
  }

  void _maybeSend(String conversationId) {
    if (_holds > 0) return;
    if (_inFlight.containsKey(conversationId)) return;
    if (_windows.containsKey(conversationId)) return;
    final pending = _pending[conversationId];
    if (pending == null || pending.isEmpty) return;
    final take = math.min(pending.length, maxMessagesPerReceipt);
    final batch = pending.sublist(0, take);
    pending.removeRange(0, take);
    if (pending.isEmpty) _pending.remove(conversationId);
    _inFlight[conversationId] = batch;
    _windows[conversationId] = Timer(window, () {
      _windows.remove(conversationId);
      _maybeSend(conversationId);
    });
    unawaited(_deliver(conversationId, batch));
  }

  Future<void> _deliver(
      String conversationId, List<PendingDeliveredReceipt> batch) async {
    var sent = false;
    try {
      // Never from the caller's stack: [add] runs inside the conversation lock
      // and the send re-takes it.
      final ids = [for (final r in batch) ...r.ids];
      await Future<void>(() => _send(conversationId, ids));
      sent = true;
    } catch (e) {
      debugPrint('delivered receipt for $conversationId failed: $e');
    }
    _inFlight.remove(conversationId);
    if (sent) {
      await _advance(conversationId, batch);
    } else {
      _failed.putIfAbsent(conversationId, () => []).addAll(batch);
    }
    _maybeSend(conversationId);
  }

  /// Moves the watermark to the newest message just confirmed, but never past
  /// a message of this conversation that is still owed a receipt.
  Future<void> _advance(
      String conversationId, List<PendingDeliveredReceipt> batch) async {
    if (!_seeded.contains(conversationId)) return;
    var target = batch.map((r) => r.serverTsMs).reduce(math.max);
    final owed = [
      ...?_pending[conversationId],
      ...?_failed[conversationId],
    ];
    for (final r in owed) {
      if (r.serverTsMs <= target) target = r.serverTsMs - 1;
    }
    try {
      await _watermarks.advance(conversationId, target);
    } catch (_) {/* best-effort; the next reconnect re-confirms */}
  }

  /// Forgets everything queued and every watermark (account switch).
  Future<void> clear() async {
    _cancelWindows();
    _pending.clear();
    _inFlight.clear();
    _failed.clear();
    _seeded.clear();
    _holds = 0;
    await _watermarks.clear();
  }

  /// Stops the timers. Whatever is still queued is dropped unconfirmed, so the
  /// next session's re-confirm sends it.
  void dispose() {
    _cancelWindows();
    _pending.clear();
  }

  void _cancelWindows() {
    for (final t in _windows.values) {
      t.cancel();
    }
    _windows.clear();
  }
}
