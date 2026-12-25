import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/history_auto_request_service.dart';

void main() {
  test('after reset() a chat that used all its attempts is asked for again',
      () async {
    String? saved;
    var now = DateTime(2026, 1, 1);
    final service = HistoryAutoRequestService(
      conversationIds: () => ['c1'],
      requestConversation: (_) async => true,
      load: () async => saved,
      save: (json) async => saved = json,
      initialDelay: Duration.zero,
      maxAttempts: 1,
      now: () => now,
    );
    await service.tick();
    now = now.add(const Duration(days: 4));

    saved = null;
    service.reset();

    expect(await service.tick(), 1);
  });
}
