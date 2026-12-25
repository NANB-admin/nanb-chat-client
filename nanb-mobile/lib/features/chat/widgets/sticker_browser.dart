import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/design_tokens.dart';
import '../../../app/providers.dart';
import '../models/my_sticker_action.dart';
import '../models/sticker_clip_exception.dart';
import '../models/sticker_image.dart';
import '../models/sticker_too_large_exception.dart';
import '../models/sticker.dart';
import '../models/sticker_import_file.dart';
import '../models/sticker_pack.dart';
import '../services/clip_player.dart';
import '../services/clip_player_factory.dart';
import '../services/clip_recorder.dart';
import '../services/sticker_bytes_loader.dart';
import '../services/sticker_catalog.dart';
import '../services/sticker_clip_editor.dart';
import '../services/sticker_collector.dart';
import '../services/user_sticker_store.dart';
import '../sticker_providers.dart';
import 'my_sticker_actions_sheet.dart';
import 'sticker_clip_recorder_sheet.dart';
import 'sticker_editor_screen.dart';
import 'sticker_thumbnail.dart';

/// The picker's "Stickers" tab: a strip of pack tabs (the user's own stickers
/// first, then the bundled packs) over a grid. Tapping a sticker calls
/// [onSelected] — it does NOT send anything itself; the host loads the bytes and
/// routes them through the encrypted media pipeline, like the GIF tab.
///
/// "My stickers" starts with a "+" tile that adds an image from the gallery, and
/// long-pressing one of your stickers opens a menu: add, replace, play or
/// remove its voice clip, or remove the sticker. Stickers are also added from a
/// chat via the message long-press "Add to stickers" action.
class StickerBrowser extends ConsumerStatefulWidget {
  const StickerBrowser({
    super.key,
    required this.onSelected,
    this.catalog,
    this.store,
    this.collector,
    this.clipEditor,
    this.createRecorder,
    this.createPlayer = createClipPlayer,
  });

  final ValueChanged<Sticker> onSelected;

  /// Injectable for tests; when null the app providers are used.
  final StickerCatalog? catalog;
  final UserStickerStore? store;
  final StickerCollector? collector;
  final StickerClipEditor? clipEditor;

  /// Builds the microphone recorder (the device's own when null) and the clip
  /// player. Injectable for tests.
  final ClipRecorder Function()? createRecorder;
  final ClipPlayer Function() createPlayer;

  @override
  ConsumerState<StickerBrowser> createState() => _StickerBrowserState();
}

class _StickerBrowserState extends ConsumerState<StickerBrowser> {
  List<StickerPack> _packs = const [];
  List<Sticker> _mine = const [];
  bool _loaded = false;

  /// 0 = "My stickers"; 1.. = the bundled packs in order.
  int _selected = 0;

  StickerCatalog get _catalog =>
      widget.catalog ?? ref.read(stickerCatalogProvider);
  UserStickerStore get _store =>
      widget.store ?? ref.read(userStickerStoreProvider);
  StickerCollector get _collector =>
      widget.collector ?? ref.read(stickerCollectorProvider);

  /// Works on the same store the grid shows.
  late final StickerClipEditor _clipEditor =
      widget.clipEditor ?? StickerClipEditor(_store);

  ClipPlayer? _player;

  /// Held from [initState] so the listener can be removed in [dispose].
  late final UserStickerStore _watched;

  @override
  void initState() {
    super.initState();
    // Stickers move to the front when sent, and arrive or leave when another
    // device syncs, while this panel is open.
    _watched = _store;
    _watched.changes.addListener(_reloadMine);
    _load();
  }

  @override
  void dispose() {
    _watched.changes.removeListener(_reloadMine);
    _player?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final packs = await _catalog.bundledPacks();
    final mine = await _listMine();
    if (!mounted) return;
    setState(() {
      _packs = packs;
      _mine = mine;
      _loaded = true;
      // Open on your own stickers once you have some; otherwise on the first
      // bundled pack so a new user lands on something to tap.
      _selected = mine.isEmpty && packs.isNotEmpty ? 1 : 0;
    });
  }

  /// The user's own stickers, or none if the store is unavailable — that must
  /// never leave the panel stuck on its spinner with the bundled packs
  /// unreachable.
  Future<List<Sticker>> _listMine() async {
    try {
      return await _store.list();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _reloadMine() async {
    final mine = await _listMine();
    if (mounted) setState(() => _mine = mine);
  }

  /// "+" tile: choose between a single edited photo and a bulk import.
  Future<void> _showAddOptions() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('add-sticker-photo'),
              leading: const Icon(Icons.photo_outlined),
              title: const Text('Photo from gallery'),
              subtitle: const Text('Crop it first'),
              onTap: () => Navigator.pop(ctx, 'photo'),
            ),
            ListTile(
              key: const ValueKey('add-sticker-import'),
              leading: const Icon(Icons.file_download_outlined),
              title: const Text('Import from files'),
              subtitle: const Text(
                  'WebP / PNG / GIF images or a .wastickers / .zip pack'),
              onTap: () => Navigator.pop(ctx, 'import'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'photo') await _addFromGallery();
    if (choice == 'import') await _importFromFiles();
  }

  /// Bulk-imports stickers saved from other apps (e.g. WhatsApp sticker images
  /// or a sticker-pack bundle) via the system file picker.
  Future<void> _importFromFiles() async {
    final messenger = ScaffoldMessenger.of(context);
    final importer = ref.read(stickerImporterProvider);
    ref.read(appLockControllerProvider).suppressNextBackgroundLock();
    final picked = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.any,
    );
    if (picked == null) return;
    final files = <StickerImportFile>[
      for (final f in picked.files)
        if (f.bytes != null)
          StickerImportFile(name: f.name, bytes: Uint8List.fromList(f.bytes!)),
    ];
    final result = await importer.import(files);
    messenger.showSnackBar(SnackBar(
      content: Text(result.added == 0
          ? (result.tooLarge > 0
              ? StickerTooLargeException.message
              : "Couldn't find any stickers in that selection.")
          : 'Imported ${result.added} sticker${result.added == 1 ? '' : 's'}'
              '${result.skipped > 0 ? ' (${result.skipped} skipped)' : ''}.'),
    ));
  }

  Future<void> _addFromGallery() async {
    final messenger = ScaffoldMessenger.of(context);
    // The gallery is a separate activity — don't re-trip the app lock on return.
    ref.read(appLockControllerProvider).suppressNextBackgroundLock();
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final mime = picked.mimeType ?? Sticker.mimeTypeFor(picked.name);
    if (!mounted) return;
    // Crop / rotate first; backing out of the editor adds nothing.
    final edited = await editSticker(context, bytes, mime);
    if (edited == null) return;
    try {
      final saved =
          await _collector.addFromBytes(edited.bytes, edited.mimeType);
      if (saved == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text("Couldn't read that image.")),
        );
      }
    } on StickerTooLargeException {
      messenger.showSnackBar(
        const SnackBar(content: Text(StickerTooLargeException.message)),
      );
    }
  }

  /// Long-press menu for one of the user's stickers.
  Future<void> _showActions(Sticker sticker) async {
    final clip = await _clipEditor.clipOf(sticker);
    if (!mounted) return;
    final action = await MyStickerActionsSheet.show(
      context,
      hasClip: clip != null,
    );
    if (action == null || !mounted) return;
    switch (action) {
      case MyStickerAction.playClip:
        if (clip == null) return;
        final player = _player ??= widget.createPlayer();
        try {
          await player.play(clip);
        } catch (_) {
          // Nothing to tell the user: the sticker is unaffected.
        }
      case MyStickerAction.recordClip:
        await _recordClip(sticker);
      case MyStickerAction.removeClip:
        await _clipEditor.detach(sticker);
      case MyStickerAction.remove:
        await _confirmRemove(sticker);
    }
  }

  /// Long-press on a bundled sticker: record a clip and keep a copy of the
  /// sticker, with that clip, in My stickers.
  Future<void> _addBundledWithClip(Sticker sticker) async {
    final messenger = ScaffoldMessenger.of(context);
    final clip = await StickerClipRecorderSheet.show(
      context,
      createRecorder: widget.createRecorder,
    );
    if (clip == null) return;
    try {
      final bytes = await loadStickerBytes(sticker, _store);
      await _clipEditor.saveCopyWithClip(
        StickerImage(bytes: bytes, mimeType: sticker.mimeType),
        clip,
      );
      messenger.showSnackBar(const SnackBar(
        content: Text('Saved to My stickers with your voice clip'),
      ));
    } on StickerClipException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _recordClip(Sticker sticker) async {
    final messenger = ScaffoldMessenger.of(context);
    final clip = await StickerClipRecorderSheet.show(
      context,
      createRecorder: widget.createRecorder,
    );
    if (clip == null) return;
    try {
      await _clipEditor.attach(sticker, clip);
      messenger.showSnackBar(
        const SnackBar(content: Text('Voice clip added to the sticker')),
      );
    } on StickerClipException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _confirmRemove(Sticker sticker) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove sticker?'),
        content: const Text('It will be deleted from My stickers.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (remove != true) return;
    await _store.remove(sticker);
  }

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    if (!_loaded) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return Column(
      children: [
        _packStrip(t),
        Expanded(child: _selected == 0 ? _mineGrid(t) : _packGrid(t)),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'Long-press a sticker to add a voice clip',
            key: const ValueKey('sticker-clip-hint'),
            style: TextStyle(color: t.textFaint, fontSize: 11),
          ),
        ),
      ],
    );
  }

  Widget _packStrip(DesignTokens t) {
    Widget tab(int index, Widget child, String label) {
      final selected = index == _selected;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Tooltip(
          message: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _selected = index),
            child: Container(
              width: 40,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? t.surfaceAlt : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: child,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        children: [
          tab(0, Icon(Icons.star_outline, color: t.textMuted), 'My stickers'),
          for (var i = 0; i < _packs.length; i++)
            tab(
              i + 1,
              StickerThumbnail(sticker: _packs[i].cover, size: 26),
              _packs[i].title,
            ),
        ],
      ),
    );
  }

  /// Lazy grid: a long "My stickers" list only builds (and reads from disk) the
  /// cells that are actually on screen.
  Widget _grid(
    int count,
    IndexedWidgetBuilder cell, {
    ChildIndexGetter? indexOfKey,
  }) {
    return GridView.builder(
      findChildIndexCallback: indexOfKey,
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      // Capped cell size: 4 columns on a phone (344 / 96), but a wide browser
      // window gets more columns instead of a few enormous stickers.
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 96,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: count,
      itemBuilder: cell,
    );
  }

  Widget _packGrid(DesignTokens t) {
    final stickers = _packs[_selected - 1].stickers;
    return _grid(stickers.length, (context, i) {
      final s = stickers[i];
      return _cell(
        s,
        onTap: () => widget.onSelected(s),
        onLongPress: () => _addBundledWithClip(s),
      );
    });
  }

  /// Where a sticker's cell is now, so reordering moves it instead of
  /// rebuilding (and re-reading) every cell after it.
  int? _mineIndexOf(Key key) {
    if (key is! ValueKey<String>) return null;
    final at = _mine.indexWhere((s) => s.id == key.value);
    return at < 0 ? null : at + 1;
  }

  Widget _mineGrid(DesignTokens t) {
    return Column(
      children: [
        Expanded(
          // Cell 0 is the "+" tile; the user's stickers follow.
          child: _grid(_mine.length + 1, indexOfKey: _mineIndexOf,
              (context, i) {
            if (i == 0) {
              return InkWell(
                key: const ValueKey('add-sticker'),
                borderRadius: BorderRadius.circular(10),
                onTap: _showAddOptions,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: t.surfaceAlt,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.add, color: t.textMuted, size: 28),
                ),
              );
            }
            final s = _mine[i - 1];
            return _cell(
              s,
              onTap: () => widget.onSelected(s),
              onLongPress: () => _showActions(s),
            );
          }),
        ),
        if (_mine.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'Tap + to add an image, or long-press any photo in a chat and '
              'choose "Add to stickers".',
              textAlign: TextAlign.center,
              style: TextStyle(color: t.textFaint, fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _cell(
    Sticker sticker, {
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    return InkWell(
      key: ValueKey(sticker.id),
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: StickerThumbnail(sticker: sticker, store: _watched),
      ),
    );
  }
}
