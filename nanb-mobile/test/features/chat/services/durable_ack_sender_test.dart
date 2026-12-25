import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/db/web/app_database_web.dart';
import 'package:nanb_chat/core/db/web/in_memory_web_db_store.dart';
import 'package:nanb_chat/core/db/web/models/web_db_write.dart';
import 'package:nanb_chat/features/chat/services/durable_ack_sender.dart';
import 'package:nanb_chat/features/chat/models/conversation.dart';

class _Store extends InMemoryWebDbStore {
  bool fails = false;

  @override
  Future<void> applyWrites(List<WebDbWrite> writes) async {
    if (fails) throw StateError('quota');
    await super.applyWrites(writes);
  }
}

const _conversation = Conversation(
  id: 'c',
  peerUsername: 'peer',
  peerAccountId: 'acc',
  peerDeviceId: 'dev',
  peerIdentityPubKey: [],
  messages: [],
  unreadCount: 0,
);

void main() {
  late _Store store;
  late AppDatabaseWeb database;
  late List<String> sent;
  late DurableAckSender sender;

  setUp(() async {
    store = _Store();
    database =
        AppDatabaseWeb(store: store, flushDelay: const Duration(hours: 1));
    await database.open(masterKeyHex: 'k');
    sent = [];
    sender = DurableAckSender(
        database: database, send: (ids) async => sent.addAll(ids));
  });

  test('the database is on disk before the ack goes', () async {
    await database.upsertConversation(_conversation);

    await sender.call(['env-1']);

    expect((await store.loadAll()).values.expand((t) => t.keys), ['c']);
  });

  test('nothing is acked when the write fails', () async {
    store.fails = true;
    await database.upsertConversation(_conversation);

    await sender.call(['env-1']);

    expect(sent, isEmpty);
  });
}
