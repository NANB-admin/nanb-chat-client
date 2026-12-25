import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/message_kind.dart';
import 'package:nanb_chat/features/chat/models/view_once_content.dart';
import 'package:nanb_chat/features/chat/voice/voice_player_controller.dart';
import 'package:nanb_chat/features/chat/widgets/view_once_viewer.dart';

Widget _host() => const MaterialApp(
      home: ViewOnceViewer(
        content: ViewOnceContent(kind: MessageKind.text, text: 'hello'),
      ),
    );


class _SilentPlayer implements PlayerSeam {
  final seeks = <Duration>[];
  final _position = StreamController<Duration>.broadcast();

  @override
  Future<void> loadBytes(List<int> bytes) async {}
  @override
  Future<void> play() => Completer<void>().future;
  @override
  Future<void> pause() async {}
  @override
  Future<void> seek(Duration to) async {
    seeks.add(to);
    _position.add(to);
  }

  @override
  Stream<Duration> get position => _position.stream;
  @override
  Stream<void> get onComplete => const Stream<void>.empty();
  @override
  Future<Duration?> totalDurationOrNull() async => const Duration(seconds: 10);
  @override
  Future<void> dispose() async {}
}

void main() {
  Future<void> openFromHost(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => ViewOnceViewer.open(
            context,
            const ViewOnceContent(kind: MessageKind.text, text: 'hello'),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('warns that it cannot be seen again', (tester) async {
    await tester.pumpWidget(_host());

    expect(
      find.text("This message won't be available in the conversation after "
          'you close it.'),
      findsOneWidget,
    );
  });

  testWidgets('Done closes it', (tester) async {
    await openFromHost(tester);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('hello'), findsNothing);
  });

  testWidgets('tapping outside closes it', (tester) async {
    await openFromHost(tester);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.text('hello'), findsNothing);
  });

  testWidgets('system back closes it', (tester) async {
    await openFromHost(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('hello'), findsNothing);
  });

  testWidgets('a view-once voice note has a seek bar that scrubs the audio',
      (tester) async {
    final player = _SilentPlayer();
    await tester.pumpWidget(MaterialApp(
      home: ViewOnceViewer(
        content: const ViewOnceContent(
            kind: MessageKind.voice, bytes: [1, 2, 3], text: ''),
        voiceController: () => VoicePlayerController(seam: player),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Slider));
    await tester.pump();

    expect(player.seeks, isNotEmpty);
  });
}
