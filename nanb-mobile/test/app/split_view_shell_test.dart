import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/split_view/pane_media_query.dart';
import 'package:nanb_chat/app/split_view/resize_divider.dart';
import 'package:nanb_chat/app/split_view/split_view_scope.dart';
import 'package:nanb_chat/app/split_view/split_view_shell.dart';

Widget _host({required double width, bool enabled = true}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: Size(width, 800)),
      child: SplitViewShell(
        enabled: enabled,
        selectedConversationId: 'c1',
        listPane: const Text('LIST'),
        banner: const Text('BANNER'),
        child: Builder(
          builder: (context) => Text(
            SplitViewScope.isSplitOf(context) ? 'DETAIL-split' : 'DETAIL-single',
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('wide window shows the list beside the detail pane',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(width: 1200));
    expect(find.text('LIST'), findsOneWidget);
    expect(find.text('DETAIL-split'), findsOneWidget);
  });

  testWidgets('narrow window shows only the routed child', (tester) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(width: 500));
    expect(find.text('LIST'), findsNothing);
    expect(find.text('DETAIL-single'), findsOneWidget);
  });

  testWidgets('disabled (mobile) never splits even when wide', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(width: 1200, enabled: false));
    expect(find.text('LIST'), findsNothing);
  });

  testWidgets('dragging the divider resizes the list pane', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(width: 1200));
    final listBox = find.ancestor(
        of: find.text('LIST'), matching: find.byType(SizedBox)).first;
    final widthBefore = tester.getSize(listBox).width;
    await tester.drag(find.byType(ResizeDivider), const Offset(100, 0));
    await tester.pump();
    expect(tester.getSize(listBox).width, greaterThan(widthBefore));
  });

  testWidgets('list pane cannot be dragged below its minimum width',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(width: 1200));
    final listBox = find.ancestor(
        of: find.text('LIST'), matching: find.byType(SizedBox)).first;
    await tester.drag(find.byType(ResizeDivider), const Offset(-900, 0));
    await tester.pump();
    expect(tester.getSize(listBox).width, SplitViewShell.minListWidth);
  });

  testWidgets('wide window draws the status banner once, across both panes',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(width: 1200));
    expect(find.text('BANNER'), findsOneWidget);
    final bannerBottom = tester.getBottomLeft(find.text('BANNER')).dy;
    expect(bannerBottom, lessThanOrEqualTo(tester.getTopLeft(find.text('LIST')).dy));
  });

  testWidgets('narrow window draws no shell banner (panes own theirs)',
      (tester) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(width: 500));
    expect(find.text('BANNER'), findsNothing);
  });

  testWidgets('divider highlights while hovered', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(width: 1200));
    final line = find.descendant(
        of: find.byType(ResizeDivider), matching: find.byType(AnimatedContainer));
    expect(tester.getSize(line).width, 1);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(ResizeDivider)));
    await tester.pumpAndSettle();
    expect(tester.getSize(line).width, 2);
  });

  testWidgets('panes report their own width, not the window width, to children',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    double? detailWidth;
    await tester.pumpWidget(MaterialApp(
      home: SplitViewShell(
        enabled: true,
        selectedConversationId: 'c1',
        listPane: const Text('LIST'),
        banner: const SizedBox.shrink(),
        child: Builder(builder: (context) {
          detailWidth = MediaQuery.of(context).size.width;
          return const Text('DETAIL');
        }),
      ),
    ));
    final actual = tester.getSize(find.byType(PaneMediaQuery).last).width;
    expect(detailWidth, actual);
    expect(detailWidth, lessThan(1200));
  });
}
