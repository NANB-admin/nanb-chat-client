import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/features/chat/conversations_notifier.dart';
import 'package:nanb_chat/features/chat/models/chat_message.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/models/sticker_clip.dart';
import 'package:nanb_chat/features/chat/services/sticker_clip_codec.dart';
import 'package:nanb_chat/features/chat/widgets/sticker_bubble.dart';

import '../support/fake_clip_player.dart';

class _MockNotifier extends Mock implements ConversationsNotifier {}

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNk+M9Q'
  'DwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  late _MockNotifier notifier;
  late FakeClipPlayer player;
  const clip = StickerClip(bytes: [3, 3, 3, 3], durationMs: 2000);

  final message = ChatMessage(
    envelopeId: 'e1',
    conversationId: 'c1',
    senderDeviceId: 'd1',
    body: '',
    serverTs: DateTime.utc(2026, 1, 1, 10, 14),
    mine: false,
    kind: MessageKind.image,
    mediaFilename: 'sticker.png',
  );

  setUpAll(() => registerFallbackValue(message));

  setUp(() {
    notifier = _MockNotifier();
    player = FakeClipPlayer();
  });

  Future<void> pumpBubble(WidgetTester tester, List<int> bytes) async {
    when(() => notifier.cachedMediaBytes(any())).thenReturn(bytes);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StickerBubbleAsync(
          message: message,
          notifier: notifier,
          createPlayer: () => player,
        ),
      ),
    ));
  }

  testWidgets('a plain sticker shows no play button', (tester) async {
    await pumpBubble(tester, _png);

    expect(find.byKey(const ValueKey('sticker-clip-button')), findsNothing);
  });

  testWidgets('a sticker with a clip shows a play button', (tester) async {
    await pumpBubble(tester, StickerClipCodec.pack(_png, clip));

    expect(find.byKey(const ValueKey('sticker-clip-button')), findsOneWidget);
  });

  testWidgets('tapping the play button plays the clip', (tester) async {
    await pumpBubble(tester, StickerClipCodec.pack(_png, clip));

    await tester.tap(find.byKey(const ValueKey('sticker-clip-button')));
    await tester.pump();

    expect(player.played.single.bytes, clip.bytes);
  });

  testWidgets('tapping the sticker itself plays the clip', (tester) async {
    await pumpBubble(tester, StickerClipCodec.pack(_png, clip));

    await tester.tap(find.byKey(const ValueKey('sticker-clip-tap')));
    await tester.pump();

    expect(player.played.single.bytes, clip.bytes);
  });

  testWidgets('the button becomes a stop button while the clip plays',
      (tester) async {
    await pumpBubble(tester, StickerClipCodec.pack(_png, clip));

    await tester.tap(find.byKey(const ValueKey('sticker-clip-button')));
    await tester.pump();

    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
  });

  testWidgets('tapping while the clip plays stops it', (tester) async {
    await pumpBubble(tester, StickerClipCodec.pack(_png, clip));
    await tester.tap(find.byKey(const ValueKey('sticker-clip-button')));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('sticker-clip-button')));
    await tester.pump();

    expect(player.stopCount, 1);
  });

  testWidgets('the button returns to play when the clip ends', (tester) async {
    await pumpBubble(tester, StickerClipCodec.pack(_png, clip));
    await tester.tap(find.byKey(const ValueKey('sticker-clip-button')));
    await tester.pump();

    player.finish();
    await tester.pump();

    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  testWidgets('a plain sticker never makes a player', (tester) async {
    var made = 0;
    when(() => notifier.cachedMediaBytes(any())).thenReturn(_png);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StickerBubbleAsync(
          message: message,
          notifier: notifier,
          createPlayer: () {
            made++;
            return player;
          },
        ),
      ),
    ));

    expect(made, 0);
  });

  testWidgets('leaving the thread disposes the player', (tester) async {
    await pumpBubble(tester, StickerClipCodec.pack(_png, clip));
    await tester.tap(find.byKey(const ValueKey('sticker-clip-button')));
    await tester.pump();

    await tester.pumpWidget(const SizedBox());

    expect(player.disposed, isTrue);
  });
}
