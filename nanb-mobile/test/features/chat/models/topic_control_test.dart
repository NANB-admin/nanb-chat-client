import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/field_version.dart';
import 'package:nanb_chat/features/chat/models/message_control.dart';
import 'package:nanb_chat/features/chat/models/topic_control.dart';

const _version = FieldVersion(5, 'dev-a');

void main() {
  test('an upsert survives encoding', () {
    const sent = TopicUpsertControl(
        topicId: 't1',
        name: 'Trip',
        createdByAccountId: 'acc-1',
        archived: true,
        version: _version);
    final read = TopicControl.tryDecode(sent.encode()) as TopicUpsertControl;
    expect(
        (
          read.topicId,
          read.name,
          read.createdByAccountId,
          read.archived,
          read.version
        ),
        ('t1', 'Trip', 'acc-1', true, _version));
  });

  test('a delete survives encoding', () {
    const sent = TopicDeleteControl(
        topicId: 't1', clientMsgIds: ['a', 'b'], version: _version);
    final read = TopicControl.tryDecode(sent.encode()) as TopicDeleteControl;
    expect((read.topicId, read.clientMsgIds.join()), ('t1', 'ab'));
  });

  test('a move to General has no topic', () {
    const sent = MessageMoveControl(
        topicId: null, clientMsgIds: ['a'], version: _version);
    final read = TopicControl.tryDecode(sent.encode()) as MessageMoveControl;
    expect(read.topicId, isNull);
  });

  test('ordinary text is not a topic control', () {
    expect(TopicControl.tryDecode('hello'), isNull);
  });

  test('a topic control is not mistaken for a message control', () {
    const sent = MessageMoveControl(
        topicId: 't1', clientMsgIds: ['a'], version: _version);
    expect(MessageControl.tryDecode(sent.encode()), isNull);
  });

  test('a topic list request survives encoding', () {
    const sent = TopicSyncRequestControl(_version);
    final read = TopicControl.tryDecode(sent.encode());
    expect(read, isA<TopicSyncRequestControl>());
  });
}
