import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../app/design_tokens.dart';
import '../../../app/widgets/app_sheet.dart';
import '../../../app/widgets/sheet_primary_button.dart';
import '../../../core/platform/secure_screen.dart';
import '../models/message_kind.dart';
import '../models/view_once_content.dart';
import '../services/temp_media_store.dart';
import '../voice/voice_player_controller.dart';

/// Shows a view-once message the one time it can be seen. Screenshots and
/// screen recording are blocked while it's open, and whatever it wrote to disk
/// (a video has to be a file to play) is deleted on close.
class ViewOnceViewer extends StatefulWidget {
  const ViewOnceViewer({
    super.key,
    required this.content,
    this.voiceController = VoicePlayerController.new,
  });

  final ViewOnceContent content;

  /// Makes the player for a voice note. Tests pass one with a fake player.
  final VoicePlayerController Function() voiceController;

  static Future<void> open(BuildContext context, ViewOnceContent content) {
    return showAppSheet<void>(
      context,
      // Panning a zoomed photo must not swipe away the only look at it.
      enableDrag: content.kind != MessageKind.image,
      builder: (_) => ViewOnceViewer(content: content),
    );
  }

  @override
  State<ViewOnceViewer> createState() => _ViewOnceViewerState();
}

class _ViewOnceViewerState extends State<ViewOnceViewer> {
  /// Temp files for this viewer are named after this, so all of them go on close.
  late final String _tempId =
      'viewonce-${DateTime.now().toUtc().microsecondsSinceEpoch}';
  final _tempStore = TempMediaStoreImpl();
  VideoPlayerController? _video;
  VoicePlayerController? _voice;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(SecureScreen.pushProtected());
    final bytes = widget.content.bytes;
    if (bytes == null) return;
    switch (widget.content.kind) {
      case MessageKind.video:
        _loadVideo(bytes);
      case MessageKind.voice:
        _loadVoice(bytes);
      default:
        break;
    }
  }

  Future<void> _loadVideo(List<int> bytes) async {
    try {
      final path =
          await _tempStore.allocate(envelopeId: _tempId, label: 'video.mp4');
      await File(path).writeAsBytes(bytes, flush: true);
      final c = VideoPlayerController.file(File(path));
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _video = c);
      await c.play();
    } catch (_) {
      if (mounted) setState(() => _error = "Couldn't play this video.");
    }
  }

  Future<void> _loadVoice(List<int> bytes) async {
    try {
      final c = widget.voiceController();
      await c.load(bytes);
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _voice = c);
      await c.toggle();
    } catch (_) {
      if (mounted) setState(() => _error = "Couldn't play this voice message.");
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    _voice?.dispose();
    unawaited(_tempStore.deleteForEnvelope(_tempId));
    unawaited(SecureScreen.popProtected());
    super.dispose();
  }

  Widget _body() {
    final c = widget.content;
    if (_error != null) return _centredText(_error!);
    switch (c.kind) {
      case MessageKind.image:
        return InteractiveViewer(
          minScale: 1,
          maxScale: 6,
          child: Center(child: Image.memory(Uint8List.fromList(c.bytes!))),
        );
      case MessageKind.video:
        final v = _video;
        if (v == null) return const Center(child: CircularProgressIndicator());
        return Center(
          child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)),
        );
      case MessageKind.voice:
        final p = _voice;
        if (p == null) return const Center(child: CircularProgressIndicator());
        return ListenableBuilder(
          listenable: p,
          builder: (_, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  iconSize: 64,
                  color: DesignTokens.of(context).accent,
                  tooltip: p.isPlaying ? 'Pause' : 'Play',
                  icon: Icon(
                      p.isPlaying ? Icons.pause_circle : Icons.play_circle),
                  onPressed: p.toggle,
                ),
                // Drag to rewind or skip ahead.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Slider(
                    value: p.progress,
                    onChanged: p.seekToFraction,
                  ),
                ),
                Text(p.durationLabel,
                    style: TextStyle(color: DesignTokens.of(context).textMuted)),
              ],
            ),
          ),
        );
      default:
        return _centredText(c.text);
    }
  }

  Widget _centredText(String text) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: DesignTokens.of(context).text, fontSize: 20)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final kind = widget.content.kind;
    final noun = switch (kind) {
      MessageKind.image => 'photo',
      MessageKind.video => 'video',
      MessageKind.voice => 'voice message',
      _ => 'message',
    };
    final caption = kind == MessageKind.text ? '' : widget.content.text;
    final tall = kind == MessageKind.image || kind == MessageKind.video;
    return AppSheet(
      title: 'View once $noun',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "This $noun won't be available in the conversation after you close "
            'it.',
            style: TextStyle(fontSize: 14, height: 1.5, color: t.textMuted),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: ColoredBox(
              color: t.sunken,
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * (tall ? 0.5 : 0.25),
                child: _body(),
              ),
            ),
          ),
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(caption,
                textAlign: TextAlign.center,
                style: TextStyle(color: t.text, fontSize: 15)),
          ],
          const SizedBox(height: 16),
          SheetPrimaryButton(
            label: 'Done',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}
