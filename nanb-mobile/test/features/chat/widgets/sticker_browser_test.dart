import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker.dart';
import 'package:nanb_chat/features/chat/models/sticker_image.dart';
import 'package:nanb_chat/features/chat/services/sticker_catalog.dart';
import 'package:nanb_chat/features/chat/services/user_sticker_store.dart';
import 'package:nanb_chat/features/chat/widgets/sticker_browser.dart';

import '../support/memory_sticker_storage.dart';
import '../support/sticker_test_helpers.dart';
import '../support/unavailable_sticker_storage.dart';

void main() {
  late UserStickerStore store;
  late List<Sticker> selected;
  final catalog = StickerCatalog.fromBundle();

  setUp(() {
    store = UserStickerStore(storage: MemoryStickerStorage());
    selected = [];
  });

  /// Mounts the browser and waits for its real (non-fake-async) asset + disk
  /// loads to finish.
  Future<void> pumpBrowser(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: StickerBrowser(
              onSelected: selected.add,
              catalog: catalog,
              store: store,
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  /// Long-presses one of my stickers and waits for its menu to slide in.
  Future<void> openMenu(WidgetTester tester, Sticker sticker) async {
    await tester.longPress(find.byKey(ValueKey(sticker.id)));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
  }

  Future<List<Sticker>> packStickers(WidgetTester tester, int pack) async {
    final packs = await tester.runAsync(catalog.bundledPacks);
    return packs![pack].stickers;
  }

  testWidgets('opens on the first bundled pack when the user has no stickers',
      (tester) async {
    final first = (await packStickers(tester, 0)).first;

    await pumpBrowser(tester);

    expect(find.byKey(ValueKey(first.id)), findsOneWidget);
  });

  testWidgets('still shows the bundled packs when the user store is unavailable',
      (tester) async {
    final first = (await packStickers(tester, 0)).first;
    store = UserStickerStore(storage: UnavailableStickerStorage());

    await pumpBrowser(tester);

    expect(find.byKey(ValueKey(first.id)), findsOneWidget);
  });

  testWidgets('tapping a bundled sticker reports that sticker',
      (tester) async {
    final first = (await packStickers(tester, 0)).first;
    await pumpBrowser(tester);

    await tester.tap(find.byKey(ValueKey(first.id)));

    expect(selected, [first]);
  });

  testWidgets('switching to another pack shows that pack\'s stickers',
      (tester) async {
    final reactionsFirst = (await packStickers(tester, 1)).first;
    await pumpBrowser(tester);

    await tester.tap(find.byTooltip('Reactions'));
    await tester.pump();

    expect(find.byKey(ValueKey(reactionsFirst.id)), findsOneWidget);
  });

  testWidgets('opens on My stickers when the user already has some',
      (tester) async {
    final mine = (await tester.runAsync(
      () => store.add(const StickerImage(bytes: tinyPng, mimeType: 'image/png')),
    ))!;

    await pumpBrowser(tester);

    expect(find.byKey(ValueKey(mine.id)), findsOneWidget);
  });

  testWidgets('My stickers offers an add tile', (tester) async {
    await tester.runAsync(
      () => store.add(const StickerImage(bytes: tinyPng, mimeType: 'image/png')),
    );

    await pumpBrowser(tester);

    expect(find.byKey(const ValueKey('add-sticker')), findsOneWidget);
  });

  testWidgets('tapping one of my stickers reports it', (tester) async {
    final mine = (await tester.runAsync(
      () => store.add(const StickerImage(bytes: tinyPng, mimeType: 'image/png')),
    ))!;
    await pumpBrowser(tester);

    await tester.tap(find.byKey(ValueKey(mine.id)));

    expect(selected, [mine]);
  });

  testWidgets('long-press then confirm removes one of my stickers',
      (tester) async {
    final mine = (await tester.runAsync(
      () => store.add(const StickerImage(bytes: tinyPng, mimeType: 'image/png')),
    ))!;
    await pumpBrowser(tester);

    await openMenu(tester, mine);
    await tester.tap(find.byKey(const ValueKey('sticker-action-remove')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Remove'));
    await settle(tester);

    expect(find.byKey(ValueKey(mine.id)), findsNothing);
  });

  testWidgets('long-press then cancel keeps the sticker', (tester) async {
    final mine = (await tester.runAsync(
      () => store.add(const StickerImage(bytes: tinyPng, mimeType: 'image/png')),
    ))!;
    await pumpBrowser(tester);

    await openMenu(tester, mine);
    await tester.tap(find.byKey(const ValueKey('sticker-action-remove')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Cancel'));
    await tester.pump();

    expect(find.byKey(ValueKey(mine.id)), findsOneWidget);
  });

  testWidgets('a used sticker moves ahead of the others', (tester) async {
    final older = (await tester.runAsync(
      () => store.add(const StickerImage(bytes: tinyPng, mimeType: 'image/png')),
    ))!;
    final newer = (await tester.runAsync(
      () => store.add(
          const StickerImage(bytes: [...tinyPng, 0], mimeType: 'image/png')),
    ))!;
    await pumpBrowser(tester);

    await tester.runAsync(() => store.markUsed(older));
    await settle(tester);

    expect(
      tester.getTopLeft(find.byKey(ValueKey(older.id))).dx,
      lessThan(tester.getTopLeft(find.byKey(ValueKey(newer.id))).dx),
    );
  });

  testWidgets('shows a sticker that arrives while it is open', (tester) async {
    await pumpBrowser(tester);
    await tester.tap(find.byTooltip('My stickers'));
    await tester.pump();

    // Started in the test's own zone, like the browser's reads, and driven to
    // completion by settle.
    final arriving = store
        .add(const StickerImage(bytes: tinyPng, mimeType: 'image/png'));
    await settle(tester);
    final arrived = await arriving;

    expect(find.byKey(ValueKey(arrived.id)), findsOneWidget);
  });
}
