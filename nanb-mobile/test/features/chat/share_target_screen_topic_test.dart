import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/app/providers.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/core/models/incoming_share.dart';
import 'package:nanb_chat/core/models/jwt_session.dart';
import 'package:nanb_chat/core/network/connection_state.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/chat/models/topic_view.dart';
import 'package:nanb_chat/features/chat/share_target_screen.dart';
import 'package:nanb_chat/features/onboarding/session_repository.dart';

import 'services/topic_test_host.dart';

class _MockNotifier extends Mock implements ConversationsNotifier {}

void main() {
  testWidgets('sharing into a chat left on a topic reopens it showing the share',
      (tester) async {
    final host = TopicTestHost(group: false);
    host.topics.showing(topicConvoId, const TopicView.of('trips'));
    host.topics.setViewedTopic(topicConvoId, null);

    final notifier = _MockNotifier();
    when(() => notifier.conversations).thenReturn([host.convo]);
    when(() => notifier.topics).thenReturn(host.topics);
    when(() => notifier.displayNameFor(host.convo)).thenReturn('Bob');
    when(() => notifier.peerAvatarDescriptor(host.convo)).thenReturn(null);
    when(() => notifier.connectionState).thenReturn(ConnectionState.connected);
    when(() => notifier.connect()).thenAnswer((_) async {});
    when(() => notifier.sendMessage(
          conversationId: topicConvoId,
          myDeviceId: 'dev-me',
          text: 'https://youtu.be/x',
        )).thenAnswer((_) async {});

    final sessions = SessionRepository(SecureStorageInMemory());
    await sessions.save(const JwtSession(
        accountId: 'me', deviceId: 'dev-me', jwt: 'j', username: 'me'));
    final router = GoRouter(initialLocation: '/share', routes: [
      GoRoute(
        path: '/share',
        builder: (_, _) => const ShareTargetScreen(
            share: IncomingShare(text: 'https://youtu.be/x')),
      ),
      GoRoute(path: '/chat/:id', builder: (_, _) => const Scaffold()),
    ]);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        conversationsProvider.overrideWith((ref) => notifier),
        sessionRepositoryProvider.overrideWithValue(sessions),
      ],
      child: MaterialApp.router(theme: buildLightTheme(), routerConfig: router),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bob'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('share-send')));
    await tester.pumpAndSettle();

    expect(host.topics.lastViewOf(topicConvoId), const TopicView.all());
  });
}
