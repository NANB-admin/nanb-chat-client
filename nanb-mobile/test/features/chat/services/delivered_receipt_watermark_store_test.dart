import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/secure_storage/secure_storage.dart';
import 'package:nanb_chat/features/chat/services/delivered_receipt_watermark_store.dart';

void main() {
  late SecureStorageInMemory storage;

  setUp(() => storage = SecureStorageInMemory());

  test('a chat with nothing confirmed has no watermark', () async {
    final store = DeliveredReceiptWatermarkStore(storage);

    expect(await store.watermarkOf('c1'), isNull);
  });

  test('an advanced watermark survives a reload', () async {
    await DeliveredReceiptWatermarkStore(storage).advance('c1', 42);

    final again = DeliveredReceiptWatermarkStore(storage);

    expect(await again.watermarkOf('c1'), 42);
  });

  test('a watermark never moves back', () async {
    final store = DeliveredReceiptWatermarkStore(storage);
    await store.advance('c1', 42);

    await store.advance('c1', 7);

    expect(await store.watermarkOf('c1'), 42);
  });

  test('clear removes the persisted watermarks', () async {
    final store = DeliveredReceiptWatermarkStore(storage);
    await store.advance('c1', 42);

    await store.clear();

    expect(
        await storage.getString(DeliveredReceiptWatermarkStore.storageKey),
        isNull);
  });

  test('an unreadable stored map starts empty', () async {
    await storage.putString(DeliveredReceiptWatermarkStore.storageKey, '{oops');

    final store = DeliveredReceiptWatermarkStore(storage);

    expect(await store.watermarkOf('c1'), isNull);
  });
}
