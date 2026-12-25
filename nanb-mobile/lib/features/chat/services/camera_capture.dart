import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../../../core/models/incoming_share.dart';
import '../../../core/models/shared_attachment.dart';
import '../models/camera_permission_denied_exception.dart';

/// Takes a photo from the chat list and wraps it as content the share-target
/// screen can send.
class CameraCapture {
  CameraCapture({
    ImagePicker? picker,
    Future<ph.PermissionStatus> Function()? requestPermission,
  })  : _picker = picker ?? ImagePicker(),
        _requestPermission =
            requestPermission ?? (() => ph.Permission.camera.request());

  final ImagePicker _picker;
  final Future<ph.PermissionStatus> Function() _requestPermission;

  /// A browser can't be relied on to open a camera (desktop shows a file
  /// dialog), and sending the result needs a local file.
  bool get isSupported => !kIsWeb;

  /// Null when the user backs out of the camera.
  Future<IncomingShare?> capture() async {
    final status = await _requestPermission();
    if (!status.isGranted) throw const CameraPermissionDeniedException();
    final photo = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 85,
    );
    if (photo == null) return null;
    return IncomingShare(
      attachments: [
        SharedAttachment(
          path: photo.path,
          mimeType: photo.mimeType ?? _mimeFromName(photo.name),
          filename: photo.name,
        ),
      ],
    );
  }

  String _mimeFromName(String name) =>
      name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
}

final cameraCaptureProvider = Provider<CameraCapture>((_) => CameraCapture());
