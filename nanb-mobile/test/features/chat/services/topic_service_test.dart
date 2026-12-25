import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/field_version.dart';
import 'package:nanb_chat/features/chat/models/topic.dart';
import 'package:nanb_chat/features/chat/models/topic_control.dart';

import 'topic_test_host.dart';

const _later = FieldVersion(5000, 'dev-peer');
const _earlier = FieldVersion(500, 'dev-peer');

TopicUpsertControl _upsert(
        {String name = 'Trip',
        String by = 'peer',
        FieldVersion version = _earlier}) =>
    TopicUpsertControl(
        topicId: 't1',
        name: name,
        createdByAccountId: by,
        archived: false,
        version: version);

MessageMoveControl _move(List<String> cids,
        {String? to = 't1', FieldVersion version = _later}) =>
    MessageMoveControl(topicId: to, clientMsgIds: cids, version: version);

TopicDeleteControl _delete(List<String> cids) =>
    TopicDeleteControl(topicId: 't1', clientMsgIds: cids, version: _later);

Future<void> _receive(TopicTestHost host, TopicControl control,
        {String from = 'dev-peer'}) =>
    host.topics.applyInbound(
        conversationId: topicConvoId,
        control: control,
        senderDeviceId: from,
        myDeviceId: 'dev-me');

Future<TopicTestHost> _host({bool group = false}) async {
  final host = TopicTestHost(group: group);
  await host.db.open(masterKeyHex: 'unused');
  return host;
}

List<String> _names(TopicTestHost host) =>
    host.topics.topicsOf(topicConvoId).map((t) => t.name).toList();

void main() {
  group('creating', () {
    test('a new topic is listed with a trimmed name', () async {
      final host = await _host();
      await host.topics.create(topicConvoId, '  Trip ');
      expect(_names(host), ['Trip']);
    });

    test('a blank name creates nothing', () async {
      final host = await _host();
      expect(await host.topics.create(topicConvoId, '   '), isNull);
    });

    test('a new topic is sent to the peer', () async {
      final host = await _host();
      await host.topics.create(topicConvoId, 'Trip');
      expect(
          TopicControl.tryDecode(host.sent.single), isA<TopicUpsertControl>());
    });

    test('a new topic is sent to our other devices', () async {
      final host = await _host();
      await host.topics.create(topicConvoId, 'Trip');
      expect(host.selfSent, host.sent);
    });

    test('saved topics are listed after loading', () async {
      final host = await _host();
      await host.db.upsertTopic(const Topic(
          id: 't1',
          conversationId: topicConvoId,
          name: 'Trip',
          createdByAccountId: 'me',
          version: _earlier));
      await host.topics.load(topicConvoId);
      expect(_names(host), ['Trip']);
    });
  });

  group('before the database is open', () {
    test('topics saved earlier are listed once it opens', () async {
      final host = TopicTestHost();
      await host.db.open(masterKeyHex: 'unused');
      await host.db.upsertTopic(const Topic(
          id: 't1',
          conversationId: topicConvoId,
          name: 'Trip',
          createdByAccountId: 'me',
          version: _earlier));
      await host.db.close();
      await host.topics.load(topicConvoId);
      await host.db.open(masterKeyHex: 'unused');
      await host.topics.load(topicConvoId);
      expect(_names(host), ['Trip']);
    });
  });

  group('when the conversation is deleted', () {
    test('its topics are no longer listed', () async {
      final host = await _host();
      await host.topics.create(topicConvoId, 'Trip');
      await host.db.deleteConversation(topicConvoId);
      host.topics.forget(topicConvoId);
      expect(_names(host), isEmpty);
    });
  });

  group('changing', () {
    test('a newer rename wins', () async {
      final host = await _host();
      await _receive(host, _upsert());
      await _receive(host, _upsert(name: 'Holiday', version: _later));
      expect(_names(host), ['Holiday']);
    });

    test('an older rename is ignored', () async {
      final host = await _host();
      await _receive(host, _upsert(version: _later));
      await _receive(host, _upsert(name: 'Old'));
      expect(_names(host), ['Trip']);
    });

    test('a deleted topic cannot be brought back', () async {
      final host = await _host();
      await _receive(host, _upsert());
      await _receive(host, _delete(const []));
      await _receive(
          host, _upsert(version: const FieldVersion(9000, 'dev-peer')));
      expect(_names(host), isEmpty);
    });
  });

  group('moving', () {
    test('a local move changes the message topic', () async {
      final host = await _host();
      await host.seed([topicMessage('a')]);
      await host.topics.move(topicConvoId, host.convo.messages, 't1');
      expect(await host.stored(), {'a': 't1'});
    });

    test('a local move names messages by client id', () async {
      final host = await _host();
      await host.seed([topicMessage('a')]);
      await host.topics.move(topicConvoId, host.convo.messages, 't1');
      final control =
          TopicControl.tryDecode(host.sent.single) as MessageMoveControl;
      expect(control.clientMsgIds, ['cid-a']);
    });

    test('a received move changes the message topic', () async {
      final host = await _host();
      await host.seed([topicMessage('a')]);
      await _receive(host, _move(['cid-a']));
      expect(await host.stored(), {'a': 't1'});
    });

    test('an older move does not undo a newer one', () async {
      final host = await _host();
      await host.seed([topicMessage('a')]);
      await _receive(host, _move(['cid-a']));
      await _receive(host, _move(['cid-a'], to: 't2', version: _earlier));
      expect(await host.stored(), {'a': 't1'});
    });

    test('a move for a message not yet here is applied when it arrives',
        () async {
      final host = await _host();
      await _receive(host, _move(['cid-a']));
      final placed = await host.topics.place(topicConvoId, topicMessage('a'));
      expect(placed?.topicId, 't1');
    });

    test('a message for a deleted topic is dropped', () async {
      final host = await _host();
      await _receive(host, _upsert());
      await _receive(host, _delete(const []));
      expect(
          await host.topics
              .place(topicConvoId, topicMessage('a'), topicId: 't1'),
          isNull);
    });
  });

  group('unread', () {
    test('a chat without topics keeps no counts', () async {
      final host = await _host();
      await host.topics.noteArrival(topicConvoId, null);
      expect(host.topics.unread.countOf(topicConvoId, null), 0);
    });
  });

  group('composing', () {
    test('a message goes into the open topic', () async {
      final host = await _host();
      host.topics.setViewedTopic(topicConvoId, 't1');
      expect(host.topics.topicForNewMessage(topicConvoId), 't1');
    });

    test('a reply from All goes into the quoted topic', () async {
      final host = await _host();
      await host.seed([topicMessage('a')]);
      await _receive(host, _move(['cid-a']));
      expect(
          host.topics.topicForNewMessage(topicConvoId, replyToId: 'a'), 't1');
    });

    test('a reply naming its original as the send path does goes there too',
        () async {
      final host = await _host();
      await host.seed([topicMessage('a')]);
      await _receive(host, _move(['cid-a']));
      expect(
          host.topics
              .topicForNewMessage(topicConvoId, replyToId: 'a#cid-a'),
          't1');
    });

    test('otherwise a message goes to General', () async {
      final host = await _host();
      expect(host.topics.topicForNewMessage(topicConvoId), isNull);
    });
  });

  group('deleting', () {
    test('deleting removes the messages in the topic only', () async {
      final host = await _host();
      await host.seed([topicMessage('a'), topicMessage('b')]);
      await _receive(host, _upsert());
      await _receive(host, _move(['cid-a'], version: _earlier));
      await _receive(host, _delete(['cid-a']));
      expect(await host.stored(), {'b': null});
    });

    test('either person can delete a topic in a 1:1', () async {
      final host = await _host();
      await _receive(host, _upsert(by: 'me'));
      await _receive(host, _delete(const []));
      expect(_names(host), isEmpty);
    });

    test('a group member cannot delete a topic someone else made', () async {
      final host = await _host(group: true);
      await _receive(host, _upsert(by: 'me'));
      await _receive(host, _delete(const []));
      expect(_names(host), ['Trip']);
    });

    test('a group creator can delete their topic', () async {
      final host = await _host(group: true);
      await _receive(host, _upsert());
      await _receive(host, _delete(const []));
      expect(_names(host), isEmpty);
    });

    test('a group admin can delete any topic', () async {
      final host = await _host(group: true);
      await _receive(host, _upsert());
      await _receive(host, _delete(const []), from: 'dev-boss');
      expect(_names(host), isEmpty);
    });

    test('a group member is not offered deletion of another topic', () async {
      final host = await _host(group: true);
      await _receive(host, _upsert());
      expect(await host.topics.canDelete(topicConvoId, 't1'), isFalse);
    });

    Future<TopicTestHost> groupTopicHolding(String author,
        {required String madeBy}) async {
      final host = await _host(group: true);
      await host.seed([topicMessage('a', by: author)]);
      await _receive(host, _upsert(by: madeBy));
      await _receive(host, _move(['cid-a'], version: _earlier));
      return host;
    }

    test('a group creator is offered deletion of a topic of their own messages',
        () async {
      final host = await groupTopicHolding('me', madeBy: 'me');
      expect(await host.topics.canDelete(topicConvoId, 't1'), isTrue);
    });

    test('a group creator is not offered deletion of others messages',
        () async {
      final host = await groupTopicHolding('peer', madeBy: 'me');
      expect(await host.topics.canDelete(topicConvoId, 't1'), isFalse);
    });

    test('a group creator delete removes their own messages', () async {
      final host = await groupTopicHolding('peer', madeBy: 'peer');
      await _receive(host, _delete(['cid-a']));
      expect(await host.stored(), isEmpty);
    });

    test('a group creator delete moves others messages to General', () async {
      final host = await groupTopicHolding('me', madeBy: 'peer');
      await _receive(host, _delete(['cid-a']));
      expect(await host.stored(), {'a': null});
    });

    test('a group creator delete cannot name others messages elsewhere',
        () async {
      final host = await _host(group: true);
      await host.seed([topicMessage('a', by: 'me')]);
      await _receive(host, _upsert());
      await _receive(host, _delete(['cid-a']));
      expect(await host.stored(), {'a': null});
    });

    test('a group admin delete removes everyone messages', () async {
      final host = await groupTopicHolding('me', madeBy: 'peer');
      await _receive(host, _delete(['cid-a']), from: 'dev-boss');
      expect(await host.stored(), isEmpty);
    });

    test('a local delete names the messages by client id', () async {
      final host = await _host();
      await host.seed([topicMessage('a')]);
      final topic = await host.topics.create(topicConvoId, 'Trip');
      await host.topics.move(topicConvoId, host.convo.messages, topic!.id);
      await host.topics.delete(topicConvoId, topic.id);
      final control =
          TopicControl.tryDecode(host.sent.last) as TopicDeleteControl;
      expect(control.clientMsgIds, ['cid-a']);
    });
  });
}
