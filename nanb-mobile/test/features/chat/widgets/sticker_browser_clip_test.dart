import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker.dart';
import 'package:nanb_chat/features/chat/models/sticker_clip.dart';
import 'package:nanb_chat/features/chat/models/sticker_image.dart';
import 'package:nanb_chat/features/chat/services/clip_recorder.dart';
import 'package:nanb_chat/features/chat/services/sticker_catalog.dart';
import 'package:nanb_chat/features/chat/services/sticker_clip_editor.dart';
import 'package:nanb_chat/features/chat/services/user_sticker_store.dart';
import 'package:nanb_chat/features/chat/widgets/sticker_browser.dart';

import '../support/fake_clip_player.dart';
import '../support/fake_clip_recorder.dart';
import '../support/memory_sticker_storage.dart';
import '../support/sticker_test_helpers.dart';

void main() {
  late UserStickerStore store;
  late StickerClipEditor editor;
  late FakeClipPlayer player;
  late FakeClipRecorder recorder;
  final catalog = StickerCatalog.fromBundle();
  const clip = StickerClip(bytes: [5, 5, 5, 5], durationMs: 3000);

  setUp(() {
    store = UserStickerStore(storage: MemoryStickerStorage());
    editor = StickerClipEditor(store);
    player = FakeClipPlayer();
    recorder = FakeClipRecorder(clip: clip);
  });

  Future<Sticker> addSticker(WidgetTester tester) async => (await tester
      .runAsync(() => store.add(const StickerImage(
          bytes: tinyPng, mimeType: 'image/png'))))!;

  Future<void> pumpBrowser(WidgetTester tester,
      {ClipRecorder Function()? recorderFactory}) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: StickerBrowser(
              onSelected: (_) {},
              catalog: catalog,
              store: store,
              clipEditor: editor,
              createPlayer: () => player,
              createRecorder: recorderFactory ?? () => recorder,
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> openMenu(WidgetTester tester, Sticker sticker) async {
    await tester.longPress(find.byKey(ValueKey(sticker.id)));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> choose(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
  }

  Future<Sticker> withClip(WidgetTester tester, Sticker sticker) async =>
      (await tester.runAsync(() => editor.attach(sticker, clip)))!;

  testWidgets('the menu of a sticker without a clip offers to add one',
      (tester) async {
    final mine = await addSticker(tester);
    await pumpBrowser(tester);

    await openMenu(tester, mine);

    expect(find.text('Add voice clip'), findsOneWidget);
  });

  testWidgets('the menu of a sticker without a clip has no play entry',
      (tester) async {
    final mine = await addSticker(tester);
    await pumpBrowser(tester);

    await openMenu(tester, mine);

    expect(find.text('Play voice clip'), findsNothing);
  });

  testWidgets('the menu of a sticker with a clip offers to replace it',
      (tester) async {
    final mine = await withClip(tester, await addSticker(tester));
    await pumpBrowser(tester);

    await openMenu(tester, mine);

    expect(find.text('Replace voice clip'), findsOneWidget);
  });

  testWidgets('the menu of a sticker with a clip offers to remove it',
      (tester) async {
    final mine = await withClip(tester, await addSticker(tester));
    await pumpBrowser(tester);

    await openMenu(tester, mine);

    expect(find.text('Remove voice clip'), findsOneWidget);
  });

  testWidgets('a sticker with a clip shows a mic badge', (tester) async {
    await withClip(tester, await addSticker(tester));
    await pumpBrowser(tester);

    expect(find.byKey(const ValueKey('sticker-clip-badge')), findsOneWidget);
  });

  testWidgets('a sticker without a clip shows no mic badge', (tester) async {
    await addSticker(tester);
    await pumpBrowser(tester);

    expect(find.byKey(const ValueKey('sticker-clip-badge')), findsNothing);
  });

  testWidgets('playing the clip from the menu plays that clip',
      (tester) async {
    final mine = await withClip(tester, await addSticker(tester));
    await pumpBrowser(tester);

    await openMenu(tester, mine);
    await choose(tester, 'sticker-action-play-clip');

    expect(player.played.single.bytes, clip.bytes);
  });

  testWidgets('recording and saving gives the sticker the clip',
      (tester) async {
    final mine = await addSticker(tester);
    await pumpBrowser(tester);

    await openMenu(tester, mine);
    await choose(tester, 'sticker-action-record-clip');
    await tester.tap(find.byKey(const ValueKey('clip-save')));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);

    expect(find.byKey(const ValueKey('sticker-clip-badge')), findsOneWidget);
  });

  testWidgets('cancelling the recording leaves the sticker without a clip',
      (tester) async {
    final mine = await addSticker(tester);
    await pumpBrowser(tester);

    await openMenu(tester, mine);
    await choose(tester, 'sticker-action-record-clip');
    await tester.tap(find.byKey(const ValueKey('clip-cancel')));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);

    expect(find.byKey(const ValueKey('sticker-clip-badge')), findsNothing);
  });

  testWidgets('the recording stops by itself at six seconds', (tester) async {
    final mine = await addSticker(tester);
    await pumpBrowser(tester);

    await openMenu(tester, mine);
    await choose(tester, 'sticker-action-record-clip');
    recorder.tick(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);

    expect(find.byKey(const ValueKey('sticker-clip-badge')), findsOneWidget);
  });

  testWidgets('a refused microphone is explained and nothing is added',
      (tester) async {
    final mine = await addSticker(tester);
    await pumpBrowser(
      tester,
      recorderFactory: () =>
          FakeClipRecorder(startError: StateError('Microphone permission denied.')),
    );

    await openMenu(tester, mine);
    await choose(tester, 'sticker-action-record-clip');

    expect(find.text('Microphone permission denied.'), findsOneWidget);
  });

  testWidgets('the browser hints that a sticker can take a voice clip',
      (tester) async {
    await pumpBrowser(tester);

    expect(find.byKey(const ValueKey('sticker-clip-hint')), findsOneWidget);
  });

  testWidgets('long-pressing a bundled sticker and recording saves a copy '
      'with the clip to My stickers', (tester) async {
    await pumpBrowser(tester);
    final packs = await tester.runAsync(catalog.bundledPacks);
    await tester.tap(find.byTooltip(packs!.first.title));
    await settle(tester);

    await tester.longPress(find.byKey(ValueKey(packs.first.stickers.first.id)));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('clip-save')));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);

    final mine = await tester.runAsync(store.list);
    expect(await tester.runAsync(() => editor.clipOf(mine!.single)), isNotNull);
  });

  testWidgets('removing the clip takes the badge off', (tester) async {
    final mine = await withClip(tester, await addSticker(tester));
    await pumpBrowser(tester);

    await openMenu(tester, mine);
    await choose(tester, 'sticker-action-remove-clip');

    expect(find.byKey(const ValueKey('sticker-clip-badge')), findsNothing);
  });
}
