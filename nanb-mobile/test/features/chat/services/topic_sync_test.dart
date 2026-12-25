import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/field_version.dart';
import 'package:nanb_chat/features/chat/models/topic.dart';
import 'package:nanb_chat/features/chat/models/topic_control.dart';

import 'topic_test_host.dart';

const _version = FieldVersion(500, 'dev-peer');

Future<TopicTestHost> _host() async {
  final host = TopicTestHost();
  await host.db.open(masterKeyHex: 'unused');
  return host;
}

Future<void> _saveTopic(TopicTestHost host) async {
  await host.db.upsertTopic(const Topic(
      id: 't1',
      conversationId: topicConvoId,
      name: 'Trip',
      createdByAccountId: 'me',
      version: _version));
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

List<TopicControl?> _decoded(List<String> bodies) =>
    [for (final b in bodies) TopicControl.tryDecode(b)];

Future<void> _receiveRequest(TopicTestHost host,
        {String from = 'dev-peer'}) =>
    host.topics.applyInbound(
        conversationId: topicConvoId,
        control: const TopicSyncRequestControl(_version),
        senderDeviceId: from,
        myDeviceId: 'dev-me');

void main() {
  group('asking for a topic list', () {
    test('an unknown topic is asked about to the other side', () async {
      final host = await _host();
      await host.topics.requestMissing(topicConvoId, ['t9']);
      expect(_decoded(host.sent).single, isA<TopicSyncRequestControl>());
    });

    test('an unknown topic is asked about to our other devices', () async {
      final host = await _host();
      await host.topics.requestMissing(topicConvoId, ['t9']);
      expect(_decoded(host.selfSent).single, isA<TopicSyncRequestControl>());
    });

    test('a known topic is not asked about', () async {
      final host = await _host();
      await _saveTopic(host);
      await host.topics.requestMissing(topicConvoId, ['t1']);
      expect(host.sent, isEmpty);
    });

    test('General is not asked about', () async {
      final host = await _host();
      await host.topics.requestMissing(topicConvoId, [null]);
      expect(host.sent, isEmpty);
    });

    test('nothing is asked while the database is closed', () async {
      final host = TopicTestHost();
      await host.topics.requestMissing(topicConvoId, ['t9']);
      expect(host.sent, isEmpty);
    });

    test('the same topic is not asked about again straight away', () async {
      final host = await _host();
      await host.topics.requestMissing(topicConvoId, ['t9']);
      await host.topics.requestMissing(topicConvoId, ['t9']);
      expect(host.sent, hasLength(1));
    });

    test('the same topic is asked about again after ten minutes', () async {
      final host = await _host();
      await host.topics.requestMissing(topicConvoId, ['t9']);
      host.clock = host.clock.add(const Duration(minutes: 11));
      await host.topics.requestMissing(topicConvoId, ['t9']);
      expect(host.sent, hasLength(2));
    });

    test('several unknown topics make one request', () async {
      final host = await _host();
      await host.topics.requestMissing(topicConvoId, ['t8', 't9']);
      expect(host.sent, hasLength(1));
    });

    test('a message in an unknown topic asks for the topic list', () async {
      final host = await _host();
      await host.topics
          .place(topicConvoId, topicMessage('m1'), topicId: 't9');
      await _settle();
      expect(_decoded(host.sent).single, isA<TopicSyncRequestControl>());
    });

    test('a message in a known topic does not ask', () async {
      final host = await _host();
      await _saveTopic(host);
      await host.topics
          .place(topicConvoId, topicMessage('m1'), topicId: 't1');
      await _settle();
      expect(host.sent, isEmpty);
    });

    test('a move into an unknown topic asks for the topic list', () async {
      final host = await _host();
      await host.topics.applyInbound(
          conversationId: topicConvoId,
          control: const MessageMoveControl(
              topicId: 't9', clientMsgIds: ['cid-m1'], version: _version),
          senderDeviceId: 'dev-peer',
          myDeviceId: 'dev-me');
      await _settle();
      expect(_decoded(host.sent).single, isA<TopicSyncRequestControl>());
    });
  });

  group('answering a request for the topic list', () {
    test('the topics are sent back', () async {
      final host = await _host();
      await _saveTopic(host);
      await _receiveRequest(host);
      await _settle();
      expect(_decoded(host.sent).single, isA<TopicUpsertControl>());
    });

    test('the answer goes only to the device that asked', () async {
      final host = await _host();
      await _saveTopic(host);
      await _receiveRequest(host);
      await _settle();
      expect(host.sentTo, ['dev-peer']);
    });

    test('a request from our own device is answered to our own devices',
        () async {
      final host = await _host();
      await _saveTopic(host);
      await _receiveRequest(host, from: 'dev-me');
      await _settle();
      expect(_decoded(host.selfSent).single, isA<TopicUpsertControl>());
    });

    test('a repeated request straight away is not answered again', () async {
      final host = await _host();
      await _saveTopic(host);
      await _receiveRequest(host);
      await _receiveRequest(host);
      await _settle();
      expect(host.sent, hasLength(1));
    });

    test('a request after a minute is answered again', () async {
      final host = await _host();
      await _saveTopic(host);
      await _receiveRequest(host);
      host.clock = host.clock.add(const Duration(minutes: 2));
      await _receiveRequest(host);
      await _settle();
      expect(host.sent, hasLength(2));
    });

    test('nothing is sent when there are no topics', () async {
      final host = await _host();
      await _receiveRequest(host);
      await _settle();
      expect(host.sent, isEmpty);
    });
  });
}
