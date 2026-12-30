import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/video/video_controls_bar.dart';
import 'package:nanb_chat/features/chat/video/video_stage.dart';

import 'fake_video_controller.dart';

void main() {
  Future<void> pump(WidgetTester tester, FakeVideoController c) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: VideoStage(controller: c, topBar: const Text('top')),
        ),
      ));

  Future<void> doubleTapAt(WidgetTester tester, Offset at) async {
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
  }

  testWidgets('the controls hide during playback', (tester) async {
    await pump(tester, FakeVideoController(playing: true));
    await tester.pump(VideoStage.hideAfter);

    expect(find.byType(VideoControlsBar), findsNothing);
  });

  testWidgets('the controls stay while paused', (tester) async {
    await pump(tester, FakeVideoController());
    await tester.pump(VideoStage.hideAfter);

    expect(find.byType(VideoControlsBar), findsOneWidget);
  });

  testWidgets('a tap on the video hides the controls', (tester) async {
    await pump(tester, FakeVideoController());

    await tester.tapAt(const Offset(100, 150));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    expect(find.byType(VideoControlsBar), findsNothing);
  });

  testWidgets('a double tap on the right skips forward', (tester) async {
    final c = FakeVideoController();
    await pump(tester, c);

    await doubleTapAt(tester, const Offset(700, 150));

    expect(c.seeks, [const Duration(seconds: 40)]);
  });

  testWidgets('a double tap on the left skips back', (tester) async {
    final c = FakeVideoController();
    await pump(tester, c);

    await doubleTapAt(tester, const Offset(100, 150));

    expect(c.seeks, [const Duration(seconds: 20)]);
  });

  testWidgets('the controls come back when the video ends', (tester) async {
    final c = FakeVideoController(playing: true);
    await pump(tester, c);
    await tester.pump(VideoStage.hideAfter);

    c.value = c.value.copyWith(isPlaying: false, isCompleted: true);
    await tester.pump();

    expect(find.byType(VideoControlsBar), findsOneWidget);
  });

  testWidgets('a spinner shows while buffering', (tester) async {
    await pump(tester, FakeVideoController(buffering: true));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
