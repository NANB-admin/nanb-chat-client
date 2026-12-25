import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../models/sticker_clip.dart';
import 'clip_player.dart';
import 'temp_media_store.dart';

/// Phones: the clip is written to a temp file and played with `just_audio`
/// (the plugin only plays from a file or URL). The file is deleted when the
/// clip is replaced or the player is disposed; the shared temp-media prefix
/// lets the startup sweep reclaim it if the app is killed mid-playback.
ClipPlayer createClipPlayer() => _JustAudioClipPlayer();

class _JustAudioClipPlayer implements ClipPlayer {
  final AudioPlayer _player = AudioPlayer();
  final ValueNotifier<bool> _playing = ValueNotifier<bool>(false);
  StreamSubscription<PlayerState>? _stateSub;
  File? _file;

  @override
  ValueListenable<bool> get playing => _playing;

  @override
  Future<void> play(StickerClip clip) async {
    await stop();
    final dir = await getTemporaryDirectory();
    final ts = DateTime.now().microsecondsSinceEpoch;
    final file = File('${dir.path}/${TempMediaStoreImpl.filePrefix}'
        'stickerclip-$ts.${clip.fileExtension}');
    await file.writeAsBytes(clip.bytes, flush: true);
    _file = file;
    await _player.setFilePath(file.path);
    _stateSub ??= _player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed) {
        _playing.value = false;
      }
    });
    _playing.value = true;
    // play() resolves only when playback ends or is paused: don't await it.
    unawaited(_player.play());
  }

  @override
  Future<void> stop() async {
    _playing.value = false;
    await _player.stop();
    await _deleteFile();
  }

  @override
  Future<void> dispose() async {
    await _stateSub?.cancel();
    await _player.dispose();
    await _deleteFile();
    _playing.dispose();
  }

  Future<void> _deleteFile() async {
    final file = _file;
    _file = null;
    try {
      await file?.delete();
    } catch (_) {/* best-effort temp cleanup */}
  }
}
