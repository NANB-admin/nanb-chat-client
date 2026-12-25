import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/topic_view.dart';

import 'topic_test_host.dart';

void main() {
  test('a view that would hide a new message gives way to All', () {
    final host = TopicTestHost();
    host.topics.showing(topicConvoId, const TopicView.of('trips'));

    host.topics.showNewMessage(topicConvoId, null);

    expect(host.topics.lastViewOf(topicConvoId), const TopicView.all());
  });

  test('a view that already shows a new message is kept', () {
    final host = TopicTestHost();
    host.topics.showing(topicConvoId, const TopicView.of('trips'));

    host.topics.showNewMessage(topicConvoId, 'trips');

    expect(host.topics.lastViewOf(topicConvoId), const TopicView.of('trips'));
  });
}
