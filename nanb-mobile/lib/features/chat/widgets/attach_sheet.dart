import 'package:flutter/material.dart';

import '../../../app/widgets/app_sheet.dart';
import 'share_tile.dart';

/// `takePhoto` / `recordVideo` capture from the camera; `photo` / `video`
/// pick from the gallery; `file` is any document; `sticker` opens the sticker
/// tab. (GIFs are sent from the emoji panel's GIF tab, not here.)
enum AttachAction { takePhoto, recordVideo, photo, video, file, sticker }

enum _Page { share, photos, camera }

/// The "Share" sheet opened from the composer. Returns the selected
/// [AttachAction] or null on dismiss. Gallery and Camera open a second page to
/// choose between a photo and a video.
class AttachSheet extends StatefulWidget {
  const AttachSheet({super.key});

  static Future<AttachAction?> show(BuildContext context) =>
      showAppSheet<AttachAction>(context, builder: (_) => const AttachSheet());

  @override
  State<AttachSheet> createState() => _AttachSheetState();
}

class _AttachSheetState extends State<AttachSheet> {
  _Page _page = _Page.share;

  Widget _choice(String icon, String label, AttachAction action) => ShareTile(
        icon: icon,
        label: label,
        onTap: () => Navigator.of(context).pop(action),
      );

  Widget _open(String icon, String label, _Page page) => ShareTile(
        icon: icon,
        label: label,
        onTap: () => setState(() => _page = page),
      );

  List<Widget> get _tiles => switch (_page) {
        _Page.share => [
            _open('photo', 'Gallery', _Page.photos),
            _open('camera', 'Camera', _Page.camera),
            _choice('document', 'Documents', AttachAction.file),
            _choice('stickers', 'Stickers', AttachAction.sticker),
          ],
        _Page.photos => [
            _choice('photo', 'Photo', AttachAction.photo),
            _choice('video', 'Video', AttachAction.video),
          ],
        _Page.camera => [
            _choice('camera', 'Take photo', AttachAction.takePhoto),
            _choice('video', 'Record video', AttachAction.recordVideo),
          ],
      };

  @override
  Widget build(BuildContext context) {
    return AppSheet(
      title: switch (_page) {
        _Page.share => 'Share',
        _Page.photos => 'Gallery',
        _Page.camera => 'Camera',
      },
      onBack: _page == _Page.share
          ? null
          : () => setState(() => _page = _Page.share),
      child: GridView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisExtent: 80,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
        ),
        children: _tiles,
      ),
    );
  }
}
