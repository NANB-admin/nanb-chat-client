import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nanb_chat/app/providers.dart';
import 'package:nanb_chat/app/router.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/core/models/jwt_session.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/onboarding/recovery_phrase_storage.dart';
import 'package:nanb_chat/features/onboarding/restore_notifier.dart';
import 'package:nanb_chat/features/onboarding/restore_screen.dart';
import 'package:nanb_chat/features/onboarding/session_repository.dart';

const _phrase =
    'boy wink flock dizzy inject enforce mercy offer wasp oil settle peasant';

const _session = JwtSession(
  accountId: 'acc-1',
  deviceId: 'dev-1',
  jwt: 'header.payload.sig',
  username: 'alice',
);

class _FakeConversations extends ChangeNotifier
    implements ConversationsNotifier {
  int resumeCalls = 0;

  @override
  Future<void> resumeAfterSignOut() async => resumeCalls++;

  @override
  void clearSignedOutForNewSession() {}

  @override
  Object? noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakeRestore implements RestoreNotifier {
  int restoreCalls = 0;

  @override
  Future<JwtSession> restoreFromPhrase({
    required String username,
    required String phrase,
    bool keepOtherDevices = false,
  }) async {
    restoreCalls++;
    return _session;
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _Harness {
  _Harness(this.conversations, this.restore);
  final _FakeConversations conversations;
  final _FakeRestore restore;
}

/// [keptSignedOut] = this device holds alice's session from a manual sign-out.
Future<_Harness> _pump(WidgetTester tester, {required bool keptSignedOut}) async {
  // Tall enough that the whole form, Restore button included, is on screen.
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final storage = SecureStorageInMemory();
  if (keptSignedOut) {
    final sessions = SessionRepository(storage);
    await sessions.save(_session);
    await sessions.setSignedOut(true);
    await RecoveryPhraseStorage(storage).save(_phrase);
  }
  final harness = _Harness(_FakeConversations(), _FakeRestore());
  final router = GoRouter(
    initialLocation: Routes.restore,
    routes: [
      GoRoute(
        path: Routes.restore,
        builder: (context, state) => const RestoreScreen(),
      ),
      GoRoute(
        path: Routes.chatList,
        builder: (context, state) => const Scaffold(body: Text('chat list')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        secureStorageProvider.overrideWithValue(storage),
        conversationsProvider.overrideWith((ref) => harness.conversations),
        restoreNotifierProvider.overrideWithValue(harness.restore),
      ],
      child: MaterialApp.router(
        theme: buildLightTheme(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

Future<void> _submit(WidgetTester tester, {required String username}) async {
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), username);
  await tester.enterText(fields.at(1), _phrase);
  await tester.ensureVisible(find.text('RESTORE'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('RESTORE'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the signed-out account resumes its kept session',
      (tester) async {
    final h = await _pump(tester, keptSignedOut: true);

    await _submit(tester, username: '@alice');

    expect(h.conversations.resumeCalls, 1);
  });

  testWidgets('the signed-out account is not restored as a new device',
      (tester) async {
    final h = await _pump(tester, keptSignedOut: true);

    await _submit(tester, username: '@alice');

    expect(h.restore.restoreCalls, 0);
  });

  testWidgets('resuming the kept session lands on the chat list',
      (tester) async {
    await _pump(tester, keptSignedOut: true);

    await _submit(tester, username: '@alice');

    expect(find.text('chat list'), findsOneWidget);
  });

  testWidgets('a different account still runs a full restore',
      (tester) async {
    final h = await _pump(tester, keptSignedOut: true);

    await _submit(tester, username: '@bob');

    expect(h.restore.restoreCalls, 1);
  });

  testWidgets('a device with no kept session still runs a full restore',
      (tester) async {
    final h = await _pump(tester, keptSignedOut: false);

    await _submit(tester, username: '@alice');

    expect(h.restore.restoreCalls, 1);
  });
}
