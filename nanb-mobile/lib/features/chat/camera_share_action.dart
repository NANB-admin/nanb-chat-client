import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import 'models/camera_permission_denied_exception.dart';
import 'services/camera_capture.dart';

/// Captures a photo and hands it to the share-target screen, where the user
/// picks the chat to send it to.
Future<void> captureAndShare(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  final pendingShare = ref.read(pendingShareProvider.notifier);
  // The camera is a separate activity; returning must not re-trip the app lock.
  ref.read(appLockControllerProvider).suppressNextBackgroundLock();
  try {
    final share = await ref.read(cameraCaptureProvider).capture();
    if (share == null) return;
    pendingShare.state = share;
    router.go(Routes.shareTarget);
  } on CameraPermissionDeniedException {
    messenger.showSnackBar(const SnackBar(
      content: Text('Camera permission is needed to take photos or videos.'),
    ));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text("Couldn't take a photo: $e")));
  }
}
