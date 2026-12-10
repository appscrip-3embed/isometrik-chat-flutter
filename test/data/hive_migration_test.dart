import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/hive_migration.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/hive_store.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/chat_database.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/open_connection.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/sqlite_store.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// Moving an install from the Hive store (SDK versions before SQLite) to
/// SQLite: what is moved, that it can be interrupted, retried and never runs
/// twice, and that a failure leaves the app on Hive as before.
void main() {
  late Directory dir;
  late String dbName;
  late List<IsmChatSdkEvent> events;

  setUp(() async {
    configureChatSdk(useDatabase: true);
    dir = await Directory.systemTemp.createTemp('ism_chat_migration_');
    dbName = 'mig_${DateTime.now().microsecondsSinceEpoch}';
    events = [];
    IsmChatConfig.onEvent = events.add;
  });
  tearDown(resetChatSdk);

  List<String> eventNames() => [for (final e in events) e.name];

  /// The Hive store exactly where earlier SDK versions kept it.
  Future<IsmChatHiveStore> openLegacy() =>
      IsmChatHiveStore.open(dbName, path: '${dir.path}/$dbName');

  /// Seeds an install of an earlier version: two chats, unsent messages,
  /// a draft and the signed-in user id.
  Future<IsmChatHiveStore> seedLegacy() async {
    final legacy = await openLegacy();
    final direct = directConversation(
      messages: {
        '1': message(sentAt: 1, body: 'first', messageId: 'm1'),
        '3': message(sentAt: 3, body: 'third', messageId: 'm3'),
        '2:m2': message(sentAt: 2, body: 'second', messageId: 'm2'),
      },
    );
    await legacy.debugPutRawConversation(
      kDirectConversationId,
      direct.toJson(),
    );
    await legacy.debugPutRawConversation(
      kGroupConversationId,
      groupConversation().toJson(),
    );
    await legacy.debugPutRawPending(kDirectConversationId, {
      '10': message(sentAt: 10, body: 'unsent 1', messageId: '').toJson(),
      '11': message(sentAt: 11, body: 'unsent 2', messageId: '').toJson(),
    });
    await legacy.putValue(
      '${IsmChatStrings.draftKeyPrefix}$kDirectConversationId',
      const IsmChatDraftModel(text: 'draft text').toJson(),
    );
    await legacy.putValue(IsmChatStrings.activeUserIdKey, kMeId);
    return legacy;
  }

  /// Everything the SDK reads back, as JSON, for before/after comparison.
  Future<Map<String, Object?>> snapshotOf(IsmChatDBWrapper db) async => {
    'conversations': [
      for (final c in await db.getAllConversations()) c.toJson(),
    ]..sort(),
    'pending': {
      for (final entry
          in (await db.getAllPendingMessagesByConversation()).entries)
        entry.key: [for (final m in entry.value.values) m.toJson()],
    },
    'drafts': {
      for (final entry in (await db.getAllDrafts()).entries)
        entry.key: entry.value.toJson(),
    },
    'activeUser': await db.userDetailsBox.get(IsmChatStrings.activeUserIdKey),
  };

  test(
    'moves every chat, unsent message and value; reads back the same',
    () async {
      final legacy = await seedLegacy();
      final before = await snapshotOf(IsmChatDBWrapper.withStore(legacy));

      final db = await IsmChatDBWrapper.create(dbName, dir.path);
      IsmChatConfig.dbWrapper = db;
      expect(db.storeName, 'sqlite');
      expect(await snapshotOf(db), before);

      // Same message order as the Hive map, so `values.first` is unchanged.
      final direct = await db.getConversation(kDirectConversationId);
      expect(direct?.messages?.keys, ['1', '3', '2:m2']);
      expect(direct?.messages?['2:m2']?.body, 'second');

      final counts = await (db.debugStore as IsmChatSqliteStore).counts();
      expect(counts.conversations, 2);
      expect(counts.messages, 3);
      expect(counts.pending, 2);

      expect(eventNames(), ['db_migration_started', 'db_migration_completed']);
      final done = events.last;
      expect(done.isError, isFalse);
      expect(done.operation, 'hive_to_sqlite');
      expect(done.message, contains('conversations=2 messages=3 pending=2'));
      expect(done.message, contains('skipped=0'));

      // Hive keeps its copy for now, marked as moved.
      expect(
        await legacy.getValue(IsmChatHiveMigration.movedMarkerKey),
        isNotNull,
      );
      expect(await legacy.conversationIds(), hasLength(2));
    },
  );

  test('close returns only once the Hive files are released', () async {
    // Hive's BoxCollection.close() does not wait for its boxes. Their files
    // were still being released after close() returned, so deleting them
    // right after (as a wipe does) made the late cleanup fail.
    final db = await IsmChatDBWrapper.create(dbName, dir.path);
    await db.saveConversation(conversation: directConversation());
    await db.close();
    await dir.delete(recursive: true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await dir.create();
  });

  test('a second launch does not move again and keeps newer data', () async {
    await seedLegacy();
    var db = await IsmChatDBWrapper.create(dbName, dir.path);
    await db.saveMessage(message(sentAt: 50, body: 'after', messageId: 'm50'));
    await db.close();
    events.clear();

    db = await IsmChatDBWrapper.create(dbName, dir.path);
    IsmChatConfig.dbWrapper = db;
    expect(events, isEmpty);
    final direct = await db.getConversation(kDirectConversationId);
    expect(direct?.messages?.keys, ['1', '3', '2:m2', '50']);
    final counts = await (db.debugStore as IsmChatSqliteStore).counts();
    expect(counts.conversations, 2);
    expect(counts.messages, 4);
  });

  test(
    'an interrupted move finishes on the next launch without duplicates',
    () async {
      final legacy = await seedLegacy();
      // The previous launch stopped after copying one chat (no done marker).
      final partial = await IsmChatSqliteStore.open(
        '${dir.path}/$dbName.sqlite',
      );
      await partial.importConversation(
        conversationId: kGroupConversationId,
        summary: jsonEncode(groupConversation().toMap()..remove('messages')),
        lastMessageAt: 0,
        messages: const [],
      );
      await partial.close();
      final before = await snapshotOf(IsmChatDBWrapper.withStore(legacy));

      final db = await IsmChatDBWrapper.create(dbName, dir.path);
      IsmChatConfig.dbWrapper = db;
      expect(db.storeName, 'sqlite');
      expect(await snapshotOf(db), before);
      final counts = await (db.debugStore as IsmChatSqliteStore).counts();
      expect(counts.conversations, 2);
      expect(counts.messages, 3);
      expect(counts.pending, 2);
    },
  );

  test('unreadable rows are skipped and the rest still moves', () async {
    final legacy = await seedLegacy();
    await legacy.debugPutRawConversation('broken', '{not json');
    await legacy.debugPutRawPending(kGroupConversationId, {'5': '{broken'});

    final db = await IsmChatDBWrapper.create(dbName, dir.path);
    IsmChatConfig.dbWrapper = db;
    expect(db.storeName, 'sqlite');
    expect(await db.getAllConversations(), hasLength(2));
    expect(events.last.name, 'db_migration_completed');
    expect(events.last.message, contains('skipped=2'));
  });

  test('a failed move keeps Hive for the session and empties SQLite', () async {
    final legacy = await seedLegacy();
    final target = _FailingStore(
      IsmChatSqliteDatabase(openIsmChatSqliteInMemory()),
    );

    final store = await IsmChatHiveMigration(
      legacy: legacy,
      target: target,
    ).run();

    expect(identical(store, legacy), isTrue);
    expect(eventNames(), ['db_migration_started', 'db_migration_failed']);
    expect(events.last.isError, isTrue);
    expect(events.last.message, contains('disk full'));
    // Unsent messages were copied before the failure; all were removed so
    // the retry starts clean, and nothing is marked done.
    final counts = await target.counts();
    expect(counts.pending, 0);
    expect(counts.conversations, 0);
    expect(await target.getMeta(IsmChatHiveMigration.doneKey), isNull);
    expect(await legacy.getValue(IsmChatHiveMigration.movedMarkerKey), isNull);
    await target.close();
  });

  test('a fresh install is marked done without writing to Hive', () async {
    final legacy = await openLegacy();
    final db = await IsmChatDBWrapper.create(dbName, dir.path);
    IsmChatConfig.dbWrapper = db;
    expect(db.storeName, 'sqlite');
    expect(events, isEmpty);
    expect(await legacy.isEmpty, isTrue);
    expect(
      await (db.debugStore as IsmChatSqliteStore).getMeta(
        IsmChatHiveMigration.doneKey,
      ),
      isNotNull,
    );
  });

  test(
    'the Hive copy is cleared once the retention period has passed',
    () async {
      final legacy = await seedLegacy();
      final target = await IsmChatSqliteStore.openInMemory();
      var now = DateTime(2026, 12);
      IsmChatHiveMigration migration() => IsmChatHiveMigration(
        legacy: legacy,
        target: target,
        clock: () => now,
      );

      await migration().run();
      now = now.add(const Duration(days: 13));
      await migration().run();
      expect(await legacy.conversationIds(), hasLength(2));

      now = now.add(const Duration(days: 2));
      await migration().run();
      expect(await legacy.isEmpty, isTrue);
      expect(
        await target.getMeta(IsmChatHiveMigration.legacyClearedKey),
        isNotNull,
      );
      // Moved data is untouched.
      expect((await target.counts()).messages, 3);
      await target.close();
    },
  );

  test('logout clears the Hive copy as well, from disk', () async {
    final legacy = await seedLegacy();
    // Hive keeps one home folder per process: ask it where the file is.
    final file = File(Hive.lazyBox<String>('${dbName}_conversation').path!);
    expect(latin1.decode(file.readAsBytesSync()), contains('third'));

    final db = await IsmChatDBWrapper.create(dbName, dir.path);
    IsmChatConfig.dbWrapper = db;
    await db.clearChatLocalDb();
    expect(await db.getAllConversations(), isEmpty);
    expect(await legacy.isEmpty, isTrue);
    // Not just marked deleted: Hive's delete records leave the old values
    // readable in the file.
    expect(latin1.decode(file.readAsBytesSync()), isNot(contains('third')));
  });

  test('a lost SQLite file is not refilled from the moved Hive copy', () async {
    await seedLegacy();
    final db = await IsmChatDBWrapper.create(dbName, dir.path);
    await db.close();
    for (final suffix in ['', '-wal', '-shm']) {
      final file = File('${dir.path}/$dbName.sqlite$suffix');
      if (file.existsSync()) file.deleteSync();
    }
    events.clear();

    final again = await IsmChatDBWrapper.create(dbName, dir.path);
    IsmChatConfig.dbWrapper = again;
    expect(again.storeName, 'sqlite');
    expect(await again.getAllConversations(), isEmpty);
    expect(events, isEmpty);
  });

  test('SQLite that cannot open falls back to Hive before the move', () async {
    await seedLegacy();
    // A folder where the database file should be: SQLite cannot open it.
    await Directory('${dir.path}/$dbName.sqlite').create();

    final db = await IsmChatDBWrapper.create(dbName, dir.path);
    IsmChatConfig.dbWrapper = db;
    expect(db.storeName, 'hive');
    expect(await db.getAllConversations(), hasLength(2));
  });
}

/// Fails while copying chats, after the unsent messages were copied.
class _FailingStore extends IsmChatSqliteStore {
  _FailingStore(super.db);

  @override
  Future<void> importConversation({
    required String conversationId,
    required String summary,
    required int lastMessageAt,
    required List<IsmChatSqliteMessageRow> messages,
  }) => throw const FileSystemException('disk full');
}
