import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/app/home/home_screen.dart';
import 'package:nanb_chat/app/providers.dart';
import 'package:nanb_chat/app/router.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/core/auth/app_lock_controller.dart';
import 'package:nanb_chat/core/models/incoming_share.dart';
import 'package:nanb_chat/core/models/shared_attachment.dart';
import 'package:nanb_chat/core/network/connection_state.dart' as conn;
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/chat/media_pipeline.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';
import 'package:nanb_chat/features/chat/models/conversation_kind.dart';
import 'package:nanb_chat/features/chat/services/camera_capture.dart';

class _Notifier extends Mock implements ConversationsNotifier {
  _Notifier(this._conversations);
  final List<Conversation> _conversations;

  @override
  List<Conversation> get conversationsUnsorted => _conversations;
  @override
  conn.ConnectionState get connectionState => conn.ConnectionState.connected;
  @override
  bool get catchupSettled => true;
  @override
  bool get hydrated => true;
  @override
  bool get databaseDegradedToMemory => false;
  @override
  Future<void> connect() async {}
  @override
  Future<void> runDisappearingSweep(Duration? ttl) async {}
  @override
  String displayNameFor(Conversation c) =>
      c.groupName ?? c.peerUsername;
  @override
  MediaDescriptor? peerAvatarDescriptor(Conversation c) => null;
}

class _Camera extends Mock implements CameraCapture {}

class _AppLock extends Mock implements AppLockController {}

const _photo = IncomingShare(
  attachments: [
    SharedAttachment(
      path: '/tmp/shot.jpg',
      mimeType: 'image/jpeg',
      filename: 'shot.jpg',
    ),
  ],
);

final _bob = Conversation(
  id: '1to1:a:b',
  peerUsername: '@bob',
  peerAccountId: 'acc-bob',
  peerDeviceId: 'dev-bob',
  peerIdentityPubKey: const [1],
  messages: const [],
  unreadCount: 3,
);

final _atlas = Conversation(
  id: 'group:uuid',
  peerUsername: '@ignored',
  peerAccountId: 'acc',
  peerDeviceId: 'dev',
  peerIdentityPubKey: const [1],
  messages: const [],
  unreadCount: 0,
  kind: ConversationKind.group,
  groupName: 'Atlas',
);

void main() {
  late _Camera camera;

  setUp(() {
    camera = _Camera();
    when(() => camera.isSupported).thenReturn(true);
  });

  Future<void> pumpHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    GoRoute stub(String path, String label) => GoRoute(
          path: path,
          builder: (_, _) => Scaffold(body: Text(label)),
        );
    final router = GoRouter(initialLocation: Routes.chatList, routes: [
      GoRoute(path: Routes.chatList, builder: (_, _) => const HomeScreen()),
      stub(Routes.settings, 'SETTINGS'),
      stub(Routes.newChat, 'NEW CHAT'),
      stub(Routes.chat, 'THREAD'),
      stub(Routes.shareTarget, 'SHARE TARGET'),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        conversationsProvider
            .overrideWith((ref) => _Notifier([_bob, _atlas])),
        secureStorageProvider.overrideWithValue(SecureStorageInMemory()),
        cameraCaptureProvider.overrideWithValue(camera),
        appLockControllerProvider.overrideWith((ref) => _AppLock()),
      ],
      child: MaterialApp.router(theme: buildLightTheme(), routerConfig: router),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('the Unread chip hides read chats', (tester) async {
    await pumpHome(tester);
    await tap(tester, find.text('Unread'));
    expect(find.text('Atlas'), findsNothing);
  });

  testWidgets('the Groups chip hides 1:1 chats', (tester) async {
    await pumpHome(tester);
    await tap(tester, find.text('Groups'));
    expect(find.text('@bob'), findsNothing);
  });

  testWidgets('the list ends with the encryption note', (tester) async {
    await pumpHome(tester);
    expect(
      find.textContaining('end-to-end encrypted', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('the overflow button opens settings', (tester) async {
    await pumpHome(tester);
    await tap(tester, find.byTooltip('More'));
    expect(find.text('SETTINGS'), findsOneWidget);
  });

  testWidgets('a captured photo goes to the share-target screen',
      (tester) async {
    when(() => camera.capture()).thenAnswer((_) async => _photo);
    await pumpHome(tester);
    await tap(tester, find.byTooltip('Camera'));
    expect(find.text('SHARE TARGET'), findsOneWidget);
  });

  testWidgets('the camera button is hidden when capture is unsupported',
      (tester) async {
    when(() => camera.isSupported).thenReturn(false);
    await pumpHome(tester);
    expect(find.byTooltip('Camera'), findsNothing);
  });

  testWidgets('People lists 1:1 contacts only', (tester) async {
    await pumpHome(tester);
    await tap(tester, find.text('People'));
    expect(find.text('Atlas'), findsNothing);
  });

  testWidgets('tapping a contact opens the chat', (tester) async {
    await pumpHome(tester);
    await tap(tester, find.text('People'));
    await tap(tester, find.text('@bob'));
    expect(find.text('THREAD'), findsOneWidget);
  });

  testWidgets('adding a contact opens the new chat screen', (tester) async {
    await pumpHome(tester);
    await tap(tester, find.text('People'));
    await tap(tester, find.byTooltip('Add contact'));
    expect(find.text('NEW CHAT'), findsOneWidget);
  });

  testWidgets('Profile opens the settings hub', (tester) async {
    await pumpHome(tester);
    await tap(tester, find.text('Profile'));
    expect(find.text('SETTINGS'), findsOneWidget);
  });

  testWidgets('system back on People returns to the chats', (tester) async {
    await pumpHome(tester);
    await tap(tester, find.text('People'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Atlas'), findsOneWidget);
  });
}
