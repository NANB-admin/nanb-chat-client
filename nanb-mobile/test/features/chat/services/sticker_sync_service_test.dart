import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/features/chat/models/sticker_image.dart';
import 'package:nanb_chat/features/chat/models/sticker_index.dart';
import 'package:nanb_chat/features/chat/models/sticker_sync_payload.dart';
import 'package:nanb_chat/features/chat/services/sticker_sync_service.dart';

import '../support/linked_sticker_devices.dart';
import '../support/sticker_device.dart';

void main() {
  late LinkedStickerDevices devices;
  late StickerDevice phone;
  late StickerDevice web;

  const png = StickerImage(bytes: [1, 2, 3], mimeType: 'image/png');
  const other = StickerImage(bytes: [9, 9, 9], mimeType: 'image/png');

  setUp(() {
    devices = LinkedStickerDevices();
    phone = devices.add('phone');
    web = devices.add('web');
  });

  tearDown(() => devices.dispose());

  test('a newly linked device gets the stickers it asks about', () async {
    final sticker = await phone.store.add(png);

    await web.service.tick();
    await devices.settle();

    expect(await web.store.list(), [sticker]);
  });

  test('a device that announces more stickers has them fetched', () async {
    final sticker = await phone.store.add(png);

    await phone.service.tick();
    await devices.settle();

    expect(await web.store.list(), [sticker]);
  });

  test('stickers held by only one device reach the other, both ways', () async {
    await phone.store.add(png);
    await web.store.add(other);

    await web.service.tick();
    await devices.settle();

    expect([
      (await phone.store.list()).length,
      (await web.store.list()).length,
    ], [2, 2]);
  });

  test('keeps the sender\'s order', () async {
    final older = await phone.store.add(png);
    final newer = await phone.store.add(other);

    await web.service.tick();
    await devices.settle();

    expect(await web.store.list(), [newer, older]);
  });

  test('delivers the exact image', () async {
    final sticker = await phone.store.add(png);

    await web.service.tick();
    await devices.settle();

    expect(await web.store.read(sticker), png.bytes);
  });

  test('a deletion reaches the other device', () async {
    final sticker = await phone.store.add(png);
    await web.service.tick();
    await devices.settle();
    // Creating the service starts it watching for edits.
    phone.service;

    await phone.store.remove(sticker);
    await devices.settle();

    expect(await web.store.list(), isEmpty);
  });

  test('a device that missed a deletion does not bring it back', () async {
    final sticker = await phone.store.add(png);
    await web.service.tick();
    await devices.settle();
    devices.dropMessages = true;
    await phone.store.remove(sticker);
    await devices.settle();
    devices.dropMessages = false;

    await web.restart().tick();
    await devices.settle();

    expect([
      await phone.store.list(),
      await web.store.list(),
    ], [isEmpty, isEmpty]);
  });

  test('a sticker added here is shared right away', () async {
    phone.service;

    final sticker = await phone.store.add(png);
    await devices.settle();

    expect(await web.store.list(), [sticker]);
  });

  test('does not upload a sticker the other device already has', () async {
    await phone.store.add(png);
    await web.store.add(png);

    await web.service.tick();
    await devices.settle();

    expect(devices.uploads, 0);
  });

  test('does not upload the same sticker again within the cooldown', () async {
    await phone.store.add(png);
    devices.dropData = true;

    await web.service.tick();
    await devices.settle();
    await web.restart().tick();
    await devices.settle();

    expect(devices.uploads, 1);
  });

  test('does not answer a reply with another state', () async {
    await web.store.add(png);

    await phone.service.applyInbound(
      conversationId: 'c1',
      payload: StickerStatePayload(await web.store.snapshot(), isReply: true),
      senderDeviceId: 'web',
      myDeviceId: 'phone',
    );
    await devices.settle();

    expect(devices.sent, isEmpty);
  });

  test('ignores a payload from a device that is not ours', () async {
    await phone.store.add(png);

    await phone.service.applyInbound(
      conversationId: 'c1',
      payload: StickerStatePayload(StickerIndex()),
      senderDeviceId: 'stranger',
      myDeviceId: 'phone',
    );
    await devices.settle();

    expect(devices.sent, isEmpty);
  });

  test('sends nothing without a chat to send through', () async {
    phone.conversations.clear();

    await phone.service.tick();

    expect(devices.sent, isEmpty);
  });

  test('sends nothing on an account with one device', () async {
    devices.remove('web');

    await phone.service.tick();

    expect(devices.sent, isEmpty);
  });

  test('tries again on the next tick once there is a chat', () async {
    phone.conversations.clear();
    await phone.service.tick();
    phone.conversations.add('c1');

    await phone.service.tick();

    expect(devices.sent, isNotEmpty);
  });

  test('does not repeat its state within the interval', () async {
    devices.dropMessages = true;
    await phone.service.tick();

    await phone.service.tick();

    expect(devices.sent, hasLength(1));
  });

  test('splits many stickers across messages', () async {
    for (var i = 0; i <= StickerSyncService.itemsPerMessage; i++) {
      await phone.store.add(StickerImage(bytes: [i], mimeType: 'image/png'));
    }

    await web.service.tick();
    await devices.settle();

    expect(devices.dataMessages, 2);
  });

  test('drops queued work after a reset', () async {
    await phone.store.add(png);

    final queued = phone.service.tick();
    phone.service.reset();
    await queued;

    expect(devices.sent, isEmpty);
  });
}
