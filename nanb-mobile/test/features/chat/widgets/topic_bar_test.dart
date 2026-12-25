import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/app/theme.dart';
import 'package:nanb_chat/features/chat/models/topic_view.dart';
import 'package:nanb_chat/features/chat/widgets/topic_bar.dart';

void main() {
  Widget host({
    int generalUnread = 0,
    ValueChanged<TopicView>? onOpen,
    VoidCallback? onCreate,
  }) =>
      MaterialApp(
        theme: buildDarkTheme(),
        home: Scaffold(
          body: TopicBar(
            view: const TopicView.all(),
            topics: const [],
            unreadOf: (_) => generalUnread,
            onOpen: onOpen ?? (_) {},
            onCreate: onCreate ?? () {},
            onManage: (_) {},
          ),
        ),
      );

  testWidgets('tapping a chip opens its view', (tester) async {
    final opened = <TopicView>[];
    await tester.pumpWidget(host(onOpen: opened.add));

    await tester.tap(find.text('General'));

    expect(opened, [TopicView.general]);
  });

  testWidgets('a chip shows its unread count', (tester) async {
    await tester.pumpWidget(host(generalUnread: 2));

    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('the Create pill starts a new topic', (tester) async {
    var created = 0;
    await tester.pumpWidget(host(onCreate: () => created++));

    await tester.tap(find.text('Create'));

    expect(created, 1);
  });
}
