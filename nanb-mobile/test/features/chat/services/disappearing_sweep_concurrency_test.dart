import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/media_pipeline.dart';
import 'package:nanb_chat/features/chat/services/disappearing_sweep.dart';
import 'package:nanb_chat/features/chat/services/media_cache.dart';
import 'package:nanb_chat/features/chat/services/temp_media_store.dart';
import 'package:nanb_chat/features/chat/video/video_thumbnail_loader.dart';

import 'topic_test_host.dart';

class _MockMedia extends Mock implements MediaPipeline {}

class _MockThumbs extends Mock implements VideoThumbnailLoader {}

/// Holds every per-message deletion until [release] completes.
class _GatedTempMediaStore implements TempMediaStore {
  final release = Completer<void>();

  @override
  Future<void> deleteForEnvelope(String envelopeId) => release.future;

  @override
  Future<String> allocate(
          {required String envelopeId, required String label}) async =>
      '';

  @override
  Future<void> sweepAll() async {}
}

class _SweepHost extends TopicTestHost {
  @override
  Iterable<Conversation> allConversations() => [convo];
}

void main() {
  test('a message added while expired media is being deleted is kept',
      () async {
    final host = _SweepHost();
    await host.db.open(masterKeyHex: '00');
    await host.seed([
      topicMessage('old', by: 'me')
          .copyWith(expiresAt: DateTime.utc(2020, 1, 1)),
    ]);
    final temp = _GatedTempMediaStore();
    final sweep = DisappearingSweep(
      host: host,
      mediaCache: MediaCache(media: _MockMedia(), thumbnailLoader: _MockThumbs()),
      tempMediaStore: temp,
      ttlProvider: () => null,
    );

    final running = sweep.runNow();
    await pumpEventQueue();
    host.setConversation(
        topicConvoId,
        host.convo.copyWith(messages: [
          ...host.convo.messages,
          topicMessage('newer', by: 'me'),
        ]));
    temp.release.complete();
    await running;

    expect([for (final m in host.convo.messages) m.envelopeId], ['newer']);
  });
}
