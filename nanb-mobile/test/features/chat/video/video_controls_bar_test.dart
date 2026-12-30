import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/video/video_controls_bar.dart';

import 'fake_video_controller.dart';

void main() {
  testWidgets('dragging the seek bar seeks once, on release', (tester) async {
    final c = FakeVideoController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: VideoControlsBar(controller: c)),
    ));

    final drag =
        await tester.startGesture(tester.getCenter(find.byType(Slider)));
    await drag.moveBy(const Offset(40, 0));
    await drag.moveBy(const Offset(40, 0));
    await drag.up();
    await tester.pump();

    expect(c.seeks, hasLength(1));
  });
}
