import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/services/ack_batcher.dart';

void main() {
  const window = Duration(milliseconds: 20);
  late List<List<String>> sent;
  late AckBatcher batcher;

  setUp(() {
    sent = [];
    batcher = AckBatcher(
      send: (ids) async => sent.add(ids),
      window: window,
      maxBatch: 3,
    );
  });

  tearDown(() => batcher.dispose());

  Future<void> afterWindow() => Future<void>.delayed(window * 2);

  test('a lone ack goes out at once', () {
    batcher.add(['a']);

    expect(sent, [
      ['a']
    ]);
  });

  test('acks arriving within the window wait for it', () {
    batcher.add(['a']);
    batcher.add(['b']);

    expect(sent, hasLength(1));
  });

  test('acks held during the window leave together when it ends', () async {
    batcher.add(['a']);
    batcher.add(['b']);
    batcher.add(['c']);

    await afterWindow();

    expect(sent.last, ['b', 'c']);
  });

  test('a full batch leaves without waiting for the window', () {
    batcher.add(['a']);
    batcher.add(['b', 'c', 'd']);

    expect(sent.last, ['b', 'c', 'd']);
  });

  test('an ack after a quiet window goes out at once again', () async {
    batcher.add(['a']);
    await afterWindow();
    await afterWindow();

    batcher.add(['b']);

    expect(sent.last, ['b']);
  });

  test('dispose sends whatever is still waiting', () {
    batcher.add(['a']);
    batcher.add(['b']);

    batcher.dispose();

    expect(sent.last, ['b']);
  });
}
