import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/models/message_control.dart';
import 'package:nanb_chat/features/chat/services/receipt_service.dart';
import 'package:nanb_chat/features/chat/services/transport_receipt_log.dart';

import 'topic_test_host.dart';

/// Holds every write until [release] completes.
class _GatedStorage extends SecureStorageInMemory {
  final release = Completer<void>();

  @override
  Future<void> putString(String key, String value) async {
    await release.future;
    await super.putString(key, value);
  }
}

void main() {
  test('a message added while a receipt is being recorded is kept', () async {
    final host = TopicTestHost();
    await host.seed([topicMessage('sent', by: 'me')]);
    final storage = _GatedStorage();
    final service = ReceiptService(host,
        transportReceipts: TransportReceiptLog(storage: storage));

    final applying = service.applyReceipt(
        topicConvoId, ReceiptKind.delivered, ['sent'],
        transportOnly: true);
    await pumpEventQueue();
    host.setConversation(
        topicConvoId,
        host.convo.copyWith(messages: [
          ...host.convo.messages,
          topicMessage('newer', by: 'me'),
        ]));
    storage.release.complete();
    await applying;

    expect([for (final m in host.convo.messages) m.envelopeId],
        ['sent', 'newer']);
  });
}
