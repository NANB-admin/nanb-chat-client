import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/sticker.dart';
import '../models/sticker_clip.dart';
import '../services/sticker_clip_codec.dart';
import '../services/user_sticker_store.dart';

/// Renders a [Sticker] (bundled asset or user-made) at picker size. The decode
/// is capped near the on-screen pixel size so a grid of dozens stays cheap.
class StickerThumbnail extends StatelessWidget {
  const StickerThumbnail({
    super.key,
    required this.sticker,
    this.store,
    this.size,
  });

  final Sticker sticker;

  /// Where a user-made sticker's bytes come from. Not needed for bundled ones.
  final UserStickerStore? store;

  /// Fixed edge length, or null to fill the available space.
  final double? size;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final decodeWidth = ((size ?? 120) * dpr).round();
    final asset = sticker.assetPath;
    if (asset != null) {
      return Image.asset(
        asset,
        width: size,
        height: size,
        cacheWidth: decodeWidth,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
    }
    return _UserSticker(
      sticker: sticker,
      store: store!,
      size: size,
      decodeWidth: decodeWidth,
    );
  }
}

/// A user-made sticker: its bytes are read once and shown from memory, so no
/// file handle stays open on it and removing it never races the image decoder.
class _UserSticker extends StatefulWidget {
  const _UserSticker({
    required this.sticker,
    required this.store,
    required this.size,
    required this.decodeWidth,
  });

  final Sticker sticker;
  final UserStickerStore store;
  final double? size;
  final int decodeWidth;

  @override
  State<_UserSticker> createState() => _UserStickerState();
}

class _UserStickerState extends State<_UserSticker> {
  Uint8List? _bytes;
  StickerClip? _clip;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final bytes = await widget.store.read(widget.sticker);
      if (!mounted) return;
      setState(() {
        if (bytes == null) {
          _failed = true;
        } else {
          // Draw the image alone; the clip, if any, is shown as a badge.
          final parts = StickerClipCodec.unpack(bytes);
          _bytes = Uint8List.fromList(parts.image);
          _clip = parts.clip;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const Icon(Icons.broken_image_outlined);
    final bytes = _bytes;
    if (bytes == null) return SizedBox(width: widget.size, height: widget.size);
    final image = Image.memory(
      bytes,
      width: widget.size,
      height: widget.size,
      cacheWidth: widget.decodeWidth,
      fit: BoxFit.contain,
      gaplessPlayback: true,
    );
    if (_clip == null) return image;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        image,
        const Positioned(
          right: 0,
          bottom: 0,
          child: DecoratedBox(
            key: ValueKey('sticker-clip-badge'),
            decoration:
                BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
            child: Padding(
              padding: EdgeInsets.all(3),
              child: Icon(Icons.mic, size: 12, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}
