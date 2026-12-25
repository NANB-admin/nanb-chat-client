import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/crypto/media_cipher.dart';
import '../models/sticker.dart';
import '../models/sticker_entry.dart';
import '../models/sticker_image.dart';
import '../models/sticker_index.dart';
import 'sticker_storage.dart';
import 'sticker_storage_factory.dart';

/// The user's own stickers: which ones they have, in what order, and which they
/// deleted. The bytes live in a [StickerStorage].
///
/// A sticker's name is the first 16 hex chars of the SHA-256 of its bytes, so
/// saving the same image twice is a no-op that just bumps it to the front, and
/// the same image has the same name on every device.
///
/// [add] and [remove] are the user's own edits and are announced on [edits] (so
/// they can be shared with their other devices). The `applyRemote*` methods
/// bring in what another device did and are not announced there.
class UserStickerStore {
  UserStickerStore({
    StickerStorage? storage,
    DateTime Function() now = DateTime.now,
  })  : _storage = storage ?? createStickerStorage(),
        _now = now;

  final StickerStorage _storage;
  final DateTime Function() _now;

  static const _indexName = '_index.json';

  /// Most deletions remembered; the oldest are forgotten first.
  static const _maxDeleted = 1000;

  final ValueNotifier<int> _revision = ValueNotifier<int>(0);
  final StreamController<Sticker> _edits = StreamController<Sticker>.broadcast();

  /// Ticks whenever the list or its order changes.
  ValueListenable<int> get changes => _revision;

  /// Each sticker the user adds or removes on this device.
  Stream<Sticker> get edits => _edits.stream;

  /// Index updates are read-modify-write, so they run one at a time.
  Future<void> _tail = Future<void>.value();

  Future<T> _serial<T>(Future<T> Function() body) {
    final result = _tail.then((_) => body());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Every saved sticker, most recently added or used first.
  Future<List<Sticker>> list() => _serial(() async {
        final items = (await _load()).items.entries.toList()
          ..sort((a, b) {
            final byUse = b.value.usedAtMs.compareTo(a.value.usedAtMs);
            return byUse != 0 ? byUse : a.key.compareTo(b.key);
          });
        return [for (final e in items) Sticker.user(e.key)];
      });

  /// The encoded image of one of the user's stickers, or null if it's gone.
  Future<List<int>?> read(Sticker sticker) async {
    final name = sticker.userName;
    if (name == null) return null;
    return _storage.read(name);
  }

  /// The stickers held and deleted, as shared with other devices.
  Future<StickerIndex> snapshot() => _serial(_load);

  Future<Sticker> add(StickerImage image) async {
    final name = await nameFor(image.bytes, image.mimeType);
    await _serial(() async {
      final index = await _load();
      if (!index.items.containsKey(name)) {
        await _storage.write(name, image.bytes);
      }
      final deletedAt = index.deleted.remove(name);
      // Newer than any deletion of it, so the deletion can't remove it again.
      final addedAt = max(_nowMs(), (deletedAt ?? 0) + 1);
      index.items[name] =
          StickerEntry(addedAtMs: addedAt, usedAtMs: _frontMs(index));
      await _save(index);
    });
    final sticker = Sticker.user(name);
    _edits.add(sticker);
    return sticker;
  }

  /// Moves a sticker the user just sent to the front.
  Future<void> markUsed(Sticker sticker) => _serial(() async {
        final index = await _load();
        final entry = index.items[sticker.id];
        if (entry == null) return;
        index.items[sticker.id] = StickerEntry(
            addedAtMs: entry.addedAtMs, usedAtMs: _frontMs(index));
        await _save(index);
      });

  Future<void> remove(Sticker sticker) async {
    final name = sticker.userName;
    if (name == null) return;
    final removed = await _serial(() async {
      final index = await _load();
      final entry = index.items.remove(name);
      if (entry == null) return false;
      await _storage.delete(name);
      index.deleted[name] = max(_nowMs(), entry.addedAtMs);
      await _save(index);
      return true;
    });
    if (removed) _edits.add(sticker);
  }

  /// Applies what another device holds and has deleted: removes what it deleted
  /// after our copy was added, and adopts newer add / use times.
  Future<void> applyRemoteState(StickerIndex remote) => _serial(() async {
        final index = await _load();
        var changed = false;
        for (final e in remote.deleted.entries) {
          final mine = index.items[e.key];
          if (mine != null) {
            if (mine.addedAtMs > e.value) continue;
            index.items.remove(e.key);
            await _storage.delete(e.key);
          }
          if (e.value > (index.deleted[e.key] ?? -1)) {
            index.deleted[e.key] = e.value;
            changed = true;
          }
        }
        for (final e in remote.items.entries) {
          final mine = index.items[e.key];
          if (mine == null) continue;
          final merged = _merge(mine, e.value);
          if (merged.addedAtMs != mine.addedAtMs ||
              merged.usedAtMs != mine.usedAtMs) {
            index.items[e.key] = merged;
            changed = true;
          }
        }
        if (changed) await _save(index);
      });

  /// Saves a sticker another device sent. Ignored (returns false) when [bytes]
  /// don't match [name], or it was deleted here after that device added it.
  Future<bool> applyRemoteSticker(
      String name, List<int> bytes, StickerEntry entry) async {
    if (!StickerIndex.isStickerName(name)) return false;
    final expected = await nameFor(bytes, Sticker.mimeTypeFor(name));
    if (expected != name) return false;
    return _serial(() async {
      final index = await _load();
      final deletedAt = index.deleted[name];
      if (deletedAt != null && deletedAt >= entry.addedAtMs) return false;
      final mine = index.items[name];
      if (mine == null) await _storage.write(name, bytes);
      index.deleted.remove(name);
      index.items[name] = mine == null ? entry : _merge(mine, entry);
      await _save(index);
      return true;
    });
  }

  /// Deletes every saved sticker and forgets all deletions. This wipes this
  /// device only; it is never shared with other devices.
  Future<void> clear() => _serial(() async {
        await _storage.clear();
        _revision.value++;
      });

  /// The storage name for an image with these bytes and type.
  static Future<String> nameFor(List<int> bytes, String mimeType) async {
    final digest = await MediaCipher.sha256(bytes);
    final hex =
        digest.take(8).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '$hex${_extension(mimeType)}';
  }

  int _nowMs() => _now().millisecondsSinceEpoch;

  /// A use time that sorts ahead of every sticker held, even ones stamped by a
  /// device whose clock runs ahead.
  int _frontMs(StickerIndex index) => index.items.values
      .fold(_nowMs(), (front, e) => max(front, e.usedAtMs + 1));

  static StickerEntry _merge(StickerEntry a, StickerEntry b) => StickerEntry(
        addedAtMs: max(a.addedAtMs, b.addedAtMs),
        usedAtMs: max(a.usedAtMs, b.usedAtMs),
      );

  /// The saved index reconciled with what storage actually holds. A sticker with
  /// no entry (saved by an earlier version) is dated by when it was written.
  Future<StickerIndex> _load() async {
    final stored =
        (await _storage.names()).where(StickerIndex.isStickerName).toSet();
    var saved = StickerIndex();
    final raw = await _storage.read(_indexName);
    if (raw != null) {
      try {
        saved = StickerIndex.fromJson(jsonDecode(utf8.decode(raw)));
      } on FormatException {
        // Damaged index: rebuild it from the stickers themselves.
      }
    }
    final index = StickerIndex(deleted: saved.deleted);
    for (final name in stored) {
      var entry = saved.items[name];
      if (entry == null) {
        final at = (await _storage.modifiedAt(name)).millisecondsSinceEpoch;
        entry = StickerEntry(addedAtMs: at, usedAtMs: at);
      }
      index.items[name] = entry;
    }
    return index;
  }

  Future<void> _save(StickerIndex index) async {
    if (index.deleted.length > _maxDeleted) {
      final oldest = index.deleted.entries.toList()
        ..sort((a, b) => a.value.compareTo(b.value));
      for (final e in oldest.take(index.deleted.length - _maxDeleted)) {
        index.deleted.remove(e.key);
      }
    }
    await _storage.write(_indexName, utf8.encode(index.encode()));
    _revision.value++;
  }

  static String _extension(String mimeType) {
    switch (mimeType) {
      case 'image/webp':
        return '.webp';
      case 'image/gif':
        return '.gif';
      case 'image/jpeg':
        return '.jpg';
      default:
        return '.png';
    }
  }
}
