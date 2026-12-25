import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../app/theme.dart';
import '../models/sticker_clip.dart';
import '../services/clip_recorder.dart';
import '../services/clip_recorder_factory.dart';

/// Bottom sheet that records a voice clip for a sticker. Starts recording as it
/// opens, stops by itself at [recordLimit], and returns the clip on Save (or
/// null on Cancel / when the microphone can't be used).
class StickerClipRecorderSheet extends StatefulWidget {
  const StickerClipRecorderSheet({super.key, this.createRecorder});

  /// The longest a clip can be recorded for.
  static const recordLimit = Duration(seconds: 6);

  /// Builds the recorder; the device's own when null. Injectable for tests.
  final ClipRecorder Function()? createRecorder;

  static Future<StickerClip?> show(
    BuildContext context, {
    ClipRecorder Function()? createRecorder,
  }) {
    return showModalBottomSheet<StickerClip?>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (_) => StickerClipRecorderSheet(createRecorder: createRecorder),
    );
  }

  @override
  State<StickerClipRecorderSheet> createState() =>
      _StickerClipRecorderSheetState();
}

class _StickerClipRecorderSheetState extends State<StickerClipRecorderSheet> {
  late final ClipRecorder _recorder;
  StreamSubscription<Duration>? _sub;
  Duration _elapsed = Duration.zero;
  String? _error;

  /// False until the microphone is actually live, so Save can't be tapped on a
  /// recording that has captured nothing yet.
  bool _live = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _recorder = (widget.createRecorder ?? createClipRecorder)();
    _start();
  }

  Future<void> _start() async {
    try {
      await _recorder.start();
      _sub = _recorder.elapsed.listen(_onElapsed);
      if (mounted) setState(() => _live = true);
    } catch (e) {
      final message = e is StateError ? e.message.toString() : e.toString();
      if (mounted) setState(() => _error = message);
    }
  }

  void _onElapsed(Duration elapsed) {
    if (!mounted) return;
    setState(() => _elapsed = elapsed);
    if (elapsed >= StickerClipRecorderSheet.recordLimit) _save();
  }

  Future<void> _save() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    final clip = await _recorder.stop();
    if (!mounted) return;
    Navigator.of(context).pop(clip);
  }

  Future<void> _cancel() async {
    await _recorder.cancel();
    if (!mounted) return;
    Navigator.of(context).pop(null);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  String _seconds(Duration d) => '0:${d.inSeconds.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    const limit = StickerClipRecorderSheet.recordLimit;
    final progress = (_elapsed.inMilliseconds / limit.inMilliseconds)
        .clamp(0.0, 1.0)
        .toDouble();
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null) ...[
              Text(_error!, style: TextStyle(color: t.danger)),
              const SizedBox(height: 12),
              TextButton(
                key: const ValueKey('clip-close'),
                onPressed: _cancel,
                child: const Text('Close'),
              ),
            ] else ...[
              Text(
                '${_seconds(_elapsed)} / ${_seconds(limit)}',
                style: monoStyle(fontSize: 22, color: t.text),
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 12),
              Text(
                _finishing
                    ? 'Saving…'
                    : _live
                        ? 'Recording…'
                        : 'Starting…',
                style: TextStyle(color: t.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    key: const ValueKey('clip-cancel'),
                    onPressed: _finishing ? null : _cancel,
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    key: const ValueKey('clip-save'),
                    onPressed: _live && !_finishing ? _save : null,
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
