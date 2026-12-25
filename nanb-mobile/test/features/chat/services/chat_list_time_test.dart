import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/chat_list_time.dart';

void main() {
  final now = DateTime(2026, 12, 25, 15);

  test('a time from today is shown on a 12-hour clock', () {
    expect(
      formatChatListTime(DateTime(2026, 12, 25, 6, 11), now: now),
      '6:11 AM',
    );
  });

  test('a time from the previous day reads Yesterday', () {
    expect(
      formatChatListTime(DateTime(2026, 12, 24, 23), now: now),
      'Yesterday',
    );
  });

  test('an older time is shown as a full date', () {
    expect(
      formatChatListTime(DateTime(2026, 11, 9), now: now),
      '11/09/2026',
    );
  });
}
