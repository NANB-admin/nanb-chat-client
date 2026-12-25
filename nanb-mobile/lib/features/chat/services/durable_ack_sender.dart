import 'package:flutter/foundation.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/durable_writes.dart';

/// Sends envelope acks only once what they consumed is on disk: the server
/// deletes an envelope on ack. When the write fails, nothing is acked and the
/// envelopes come back on a later catch-up.
class DurableAckSender {
  DurableAckSender({
    required AppDatabase database,
    required Future<void> Function(List<String>) send,
  })  : _database = database,
        _send = send;

  final AppDatabase _database;
  final Future<void> Function(List<String>) _send;

  Future<void> call(List<String> envelopeIds) async {
    if (_database case final DurableWrites writes) {
      try {
        await writes.flush();
      } catch (e) {
        debugPrint('ack held back, database write failed: $e');
        return;
      }
    }
    await _send(envelopeIds);
  }
}
