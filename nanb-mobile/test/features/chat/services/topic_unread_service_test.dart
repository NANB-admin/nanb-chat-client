import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/models/topic_view.dart';
import 'package:nanb_chat/features/chat/services/topic_unread_service.dart';

void main() {
  test('a message in a topic that is not on screen is counted', () async {
    final unread = TopicUnreadService();
    await unread.setOnScreen('c', TopicView.general);
    await unread.noteArrival('c', 't1');
    expect(unread.countOf('c', 't1'), 1);
  });

  test('a message in the open topic is not counted', () async {
    final unread = TopicUnreadService();
    await unread.setOnScreen('c', const TopicView.of('t1'));
    await unread.noteArrival('c', 't1');
    expect(unread.countOf('c', 't1'), 0);
  });

  test('opening one topic leaves the others unread', () async {
    final unread = TopicUnreadService();
    await unread.noteArrival('c', 't1');
    await unread.noteArrival('c', 't2');
    await unread.setOnScreen('c', const TopicView.of('t1'));
    expect(unread.countOf('c', 't2'), 1);
  });

  test('opening All marks every topic seen', () async {
    final unread = TopicUnreadService();
    await unread.noteArrival('c', 't1');
    await unread.setOnScreen('c', const TopicView.all());
    expect(unread.countOf('c', 't1'), 0);
  });

  test('counts survive a restart', () async {
    final storage = SecureStorageInMemory();
    await TopicUnreadService(storage: storage).noteArrival('c', null);
    final restarted = TopicUnreadService(storage: storage);
    await restarted.noteArrival('c', null);
    expect(restarted.countOf('c', null), 2);
  });
}
