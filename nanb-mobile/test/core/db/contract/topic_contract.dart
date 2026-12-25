import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/db/app_database.dart';
import 'package:nanb_chat/features/chat/models/field_version.dart';
import 'package:nanb_chat/features/chat/models/pending_placement.dart';
import 'package:nanb_chat/features/chat/models/topic.dart';
import 'package:nanb_chat/features/chat/models/topic_filter.dart';
import 'package:nanb_chat/features/chat/models/topic_placement.dart';

import 'contract_fixtures.dart';

Topic _topic(String id, {String convoId = 'c1', String name = 'Trip'}) => Topic(
      id: id,
      conversationId: convoId,
      name: name,
      createdByAccountId: 'acc-1',
      version: const FieldVersion(10, 'dev-a'),
    );

const _inTrip = TopicPlacement('t1', FieldVersion(20, 'dev-b'));

PendingPlacement _pending({String convoId = 'c1'}) => PendingPlacement(
      conversationId: convoId,
      clientMsgId: 'cid-1',
      placement: _inTrip,
    );

Future<AppDatabase> _withMixedMessages(AppDatabase Function() create) async {
  final db = await openDb(create);
  await db.upsertConversation(convo('c1'));
  await db.upsertMessages('c1', [
    msg('g1', 1000),
    msg('t1a', 2000).copyWith(placement: _inTrip),
    msg('g2', 3000),
    msg('t1b', 4000).copyWith(placement: _inTrip),
  ]);
  return db;
}

void runTopicContract(AppDatabase Function() create) {
  group('topics', () {
    test('a saved topic is loaded back with all its fields', () async {
      final db = await openDb(create);
      final saved = _topic('t1').copyWith(archived: true, deleted: true);
      await db.upsertTopic(saved);
      expect(await db.loadTopics('c1'), [saved]);
    });

    test('saving a topic again replaces it', () async {
      final db = await openDb(create);
      await db.upsertTopic(_topic('t1'));
      await db.upsertTopic(_topic('t1', name: 'Holiday'));
      expect((await db.loadTopics('c1')).map((t) => t.name), ['Holiday']);
    });

    test('topics are scoped to their conversation', () async {
      final db = await openDb(create);
      await db.upsertTopic(_topic('t1'));
      await db.upsertTopic(_topic('t2', convoId: 'c2'));
      expect((await db.loadTopics('c1')).map((t) => t.id), ['t1']);
    });

    test('deleting a conversation deletes its topics', () async {
      final db = await openDb(create);
      await db.upsertConversation(convo('c1'));
      await db.upsertTopic(_topic('t1'));
      await db.deleteConversation('c1');
      expect(await db.loadTopics('c1'), isEmpty);
    });

    test('clearAll deletes topics', () async {
      final db = await openDb(create);
      await db.upsertTopic(_topic('t1'));
      await db.clearAll();
      expect(await db.loadTopics('c1'), isEmpty);
    });
  });

  group('message topics', () {
    test('a message keeps its topic and move version', () async {
      final db = await _withMixedMessages(create);
      expect((await db.getMessage('t1a'))?.placement, _inTrip);
    });

    test('a topic filter returns only that topic', () async {
      final db = await _withMixedMessages(create);
      expect(
          ids(await db.loadMessages('c1',
              limit: 10, topic: const TopicFilter('t1'))),
          ['t1a', 't1b']);
    });

    test('the General filter returns only messages without a topic', () async {
      final db = await _withMixedMessages(create);
      expect(
          ids(await db.loadMessages('c1',
              limit: 10, topic: TopicFilter.general)),
          ['g1', 'g2']);
    });

    test('no filter returns every topic', () async {
      final db = await _withMixedMessages(create);
      expect(await db.loadMessages('c1', limit: 10), hasLength(4));
    });

    test('the limit applies after the topic filter', () async {
      final db = await _withMixedMessages(create);
      expect(
          ids(await db.loadMessages('c1',
              limit: 1, topic: TopicFilter.general)),
          ['g2']);
    });
  });

  group('pending placements', () {
    test('a pending placement is returned for its message', () async {
      final db = await openDb(create);
      await db.savePendingPlacement(_pending());
      expect(await db.takePendingPlacement('c1', 'cid-1'), _pending());
    });

    test('a pending placement is returned only once', () async {
      final db = await openDb(create);
      await db.savePendingPlacement(_pending());
      await db.takePendingPlacement('c1', 'cid-1');
      expect(await db.takePendingPlacement('c1', 'cid-1'), isNull);
    });

    test('a pending placement is scoped to its conversation', () async {
      final db = await openDb(create);
      await db.savePendingPlacement(_pending(convoId: 'c2'));
      expect(await db.takePendingPlacement('c1', 'cid-1'), isNull);
    });

    test('deleting a conversation deletes its pending placements', () async {
      final db = await openDb(create);
      await db.upsertConversation(convo('c1'));
      await db.savePendingPlacement(_pending());
      await db.deleteConversation('c1');
      expect(await db.takePendingPlacement('c1', 'cid-1'), isNull);
    });
  });
}
