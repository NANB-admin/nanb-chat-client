import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/features/chat/models/camera_permission_denied_exception.dart';
import 'package:nanb_chat/features/chat/services/camera_capture.dart';
import 'package:permission_handler/permission_handler.dart';

class _MockPicker extends Mock implements ImagePicker {}

void main() {
  late _MockPicker picker;

  setUp(() => picker = _MockPicker());

  CameraCapture capture(PermissionStatus status) => CameraCapture(
        picker: picker,
        requestPermission: () async => status,
      );

  void stubPhoto(XFile? photo) {
    when(() => picker.pickImage(
          source: ImageSource.camera,
          maxWidth: any(named: 'maxWidth'),
          maxHeight: any(named: 'maxHeight'),
          imageQuality: any(named: 'imageQuality'),
        )).thenAnswer((_) async => photo);
  }

  test('a photo becomes a shareable image attachment', () async {
    stubPhoto(XFile('/tmp/shot.jpg'));

    final share = await capture(PermissionStatus.granted).capture();

    expect(share?.attachments.single.mimeType, 'image/jpeg');
  });

  test('backing out of the camera yields nothing', () async {
    stubPhoto(null);

    expect(await capture(PermissionStatus.granted).capture(), isNull);
  });

  test('a refused camera permission is reported', () async {
    expect(
      capture(PermissionStatus.denied).capture(),
      throwsA(isA<CameraPermissionDeniedException>()),
    );
  });
}
