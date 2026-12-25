import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../../app/providers.dart';
import '../../../core/platform/browser_object_url.dart';
import '../../../core/platform/web_media_stream.dart';
import '../conversations_notifier.dart';
import '../models/chat_message.dart';
import '../services/gallery_saver.dart';
import 'video_controls_bar.dart';

/// Fullscreen video player. Navigated to with conversationId + envelopeId;
/// pulls the message from `conversationsProvider`, decrypts bytes via
/// `mediaFileFor` (a decrypted temp file — `video_player` has no in-memory data
/// source on mobile; a large chunked video streams to it chunk by chunk), then
/// plays.
class VideoPlayerScreen extends ConsumerStatefulWidget {
  const VideoPlayerScreen({
    super.key,
    required this.conversationId,
    required this.envelopeId,
  });

  final String conversationId;
  final String envelopeId;

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  VideoPlayerController? _controller;
  File? _tempFile;
  Future<void> Function()? _closeStream;
  WebMediaStream? _webStream;
  String? _objectUrl;
  ChatMessage? _message;
  String? _error;

  /// Download progress (0..1) of a large video, or null while unknown.
  double? _progress;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final notifier = ref.read(conversationsProvider);
      final convo = notifier.byId(widget.conversationId);
      ChatMessage? msg;
      if (convo != null) {
        for (final m in convo.messages) {
          if (m.envelopeId == widget.envelopeId) {
            msg = m;
            break;
          }
        }
      }
      if (msg == null) {
        if (mounted) setState(() => _error = 'Message not found.');
        return;
      }
      if (mounted) setState(() => _message = msg);
      final VideoPlayerController c;
      if (kIsWeb) {
        final bytes = await notifier.mediaBytesFor(msg);
        final stream = bytes == null && notifier.isChunkedMedia(msg)
            ? await notifier.startWebVideoStream(msg)
            : null;
        // No filesystem in a browser: play from a blob: URL instead.
        final String? url;
        if (bytes != null) {
          url = createObjectUrl(bytes, 'video/mp4');
          // This URL is ours to revoke when the player closes.
          _objectUrl = url;
        } else if (stream != null) {
          // A large video plays progressively through the media service worker.
          _webStream = stream;
          url = stream.url;
        } else if (notifier.isChunkedMedia(msg)) {
          // No service worker: a large video built chunk by chunk. The notifier keeps this URL so
          // re-opening doesn't download it again, so it is NOT revoked here.
          url = await notifier.mediaObjectUrlFor(
            msg,
            mimeType: 'video/mp4',
            onProgress: (done, total) {
              if (mounted) setState(() => _progress = done / total);
            },
          );
        } else {
          url = null;
        }
        if (url == null) {
          if (mounted) setState(() => _error = 'Could not load video.');
          return;
        }
        c = VideoPlayerController.networkUrl(Uri.parse(url));
      } else if (await _streamIfChunked(notifier, msg) case final streamed?) {
        c = streamed;
      } else {
        final path = await notifier.mediaFileFor(
          msg,
          label: 'video.mp4',
          onProgress: (done, total) {
            if (mounted) setState(() => _progress = done / total);
          },
        );
        if (path == null) {
          if (mounted) setState(() => _error = 'Could not load video.');
          return;
        }
        final f = File(path);
        // A large video's file is kept so re-opening doesn't download it again
        // (it is reclaimed with its message); a small one is removed when the
        // player closes, as before.
        _tempFile = notifier.isChunkedMedia(msg) ? null : f;
        c = VideoPlayerController.file(f);
      }
      try {
        await c.initialize();
        await c.play();
      } catch (_) {
        // Initialize/play failed — dispose the half-constructed controller
        // before it leaks into the outer catch block.
        await c.dispose();
        rethrow;
      }
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _controller = c);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  /// Mobile: a large video plays from a loopback stream as it downloads rather
  /// than after the whole file is fetched. Null for an ordinary (single-object)
  /// video, which can only be verified whole and so uses the file path.
  Future<VideoPlayerController?> _streamIfChunked(
    ConversationsNotifier notifier,
    ChatMessage msg,
  ) async {
    // Discovers whether it is chunked (returns bytes for an ordinary video).
    final bytes = await notifier.mediaBytesFor(msg);
    if (bytes != null || !notifier.isChunkedMedia(msg)) return null;
    final stream = await notifier.startVideoStream(msg);
    if (stream == null) return null;
    _closeStream = stream.close;
    return VideoPlayerController.networkUrl(stream.url);
  }

  @override
  void dispose() {
    _closeStream?.call();
    _webStream?.close();
    _controller?.dispose();
    // Best-effort cleanup; the OS evicts the temp dir eventually anyway.
    _tempFile?.delete().ignore();
    final url = _objectUrl;
    if (url != null) revokeObjectUrl(url);
    super.dispose();
  }

  Future<void> _save() {
    final m = _message!;
    return GallerySaver.save(
      context,
      loadBytes: () => ref.read(conversationsProvider).mediaBytesFor(m),
      filename: m.mediaFilename ?? 'video-${m.envelopeId}.mp4',
      envelopeId: m.envelopeId,
      isImage: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          if (_message != null)
            IconButton(
              tooltip: 'Save to gallery',
              icon: const Icon(Icons.download),
              onPressed: _save,
            ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Text(_error!, style: const TextStyle(color: Colors.white)))
          : _controller == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(value: _progress),
                      if (_progress != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Downloading… ${(_progress! * 100).round()}%',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ],
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: _controller!.value.aspectRatio,
                          child: VideoPlayer(_controller!),
                        ),
                      ),
                    ),
                    VideoControlsBar(controller: _controller!),
                  ],
                ),
    );
  }
}
