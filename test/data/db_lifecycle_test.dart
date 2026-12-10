import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/sqlite_store.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// The SQLite store across an app's life: logins, logouts, a second engine
/// of the app, and a rollback to an older build.
void main() {
  late Directory dir;
  late String dbName;

  setUp(() async {
    configureChatSdk();
    IsmChatDBWrapper.debugEncryptOnThisPlatform = false;
    dir = await Directory.systemTemp.createTemp('ism_chat_lifecycle_');
    dbName = 'life_${DateTime.now().microsecondsSinceEpoch}';
  });

  tearDown(() async {
    IsmChatDBWrapper.debugEncryptOnThisPlatform = null;
    await resetChatSdk();
    await dir.delete(recursive: true);
  });

  String filePath() => '${dir.path}/$dbName.sqlite';

  /// The bytes of the database and its log, as text.
  String onDisk() => [
    for (final suffix in ['', '-wal'])
      if (File('${filePath()}$suffix').existsSync())
        latin1.decode(File('${filePath()}$suffix').readAsBytesSync()),
  ].join();

  test(
    'a second initialize (the next login) closes the first database',
    () async {
      // initialize() puts the files where path_provider points: the temp dir.
      final name = 'reinit_${DateTime.now().microsecondsSinceEpoch}';
      addTearDown(() async {
        for (final entity in Directory.systemTemp.listSync()) {
          if (entity.path.split(Platform.pathSeparator).last.startsWith(name)) {
            await entity.delete(recursive: true);
          }
        }
      });
      Future<IsmChatDBWrapper> initialize() async {
        await IsmChat.i.initialize(
          communicationConfig: IsmChatConfig.communicationConfig,
          kNavigatorKey: GlobalKey<NavigatorState>(),
          databaseName: name,
          mqttProperties: IsmMqttProperties(shouldSetupMqtt: false),
        );
        return IsmChatConfig.dbWrapper!;
      }

      final first = await initialize();
      expect(first.storeName, 'sqlite');
      final second = await initialize();
      expect(second, isNot(same(first)));
      expect(first.isClosed, isTrue);
      expect(second.isClosed, isFalse);
      await second.saveConversation(conversation: directConversation());
      expect(await second.getConversation(kDirectConversationId), isNotNull);
    },
  );

  test('logout leaves none of the deleted messages in the file', () async {
    const secret = 'the vault code is 4711';
    var db = await IsmChatDBWrapper.create(dbName, dir.path);
    await db.saveConversation(
      conversation: directConversation(
        messages: {
          for (var i = 0; i < 200; i++)
            '$i': message(sentAt: i, body: '$secret #$i', messageId: 'm$i'),
        },
      ),
    );
    await db.close();
    expect(onDisk(), contains(secret));

    db = await IsmChatDBWrapper.create(dbName, dir.path);
    await db.clearChatLocalDb();
    await db.close();
    expect(onDisk(), isNot(contains(secret)));

    // And the emptied database keeps working.
    db = await IsmChatDBWrapper.create(dbName, dir.path);
    expect(await db.getAllConversations(), isEmpty);
    await db.saveConversation(conversation: directConversation());
    expect(await db.getConversation(kDirectConversationId), isNotNull);
    await db.close();
  });

  test('a second engine of the app can write at the same time', () async {
    final a = await IsmChatSqliteStore.open(filePath());
    final b = await IsmChatSqliteStore.open(filePath());
    addTearDown(() async {
      await a.close();
      await b.close();
    });
    await Future.wait([
      for (var i = 0; i < 50; i++) ...[
        a.putValue('a$i', '$i'),
        b.putValue('b$i', '$i'),
      ],
    ]);
    expect(await a.getKeys(), hasLength(100));
    expect(await b.getValue('a49'), '49');
  });

  test('a file from a newer SDK (app rolled back) starts over', () async {
    var store = await IsmChatSqliteStore.open(filePath());
    await store.putValue('k', 'v');
    await store.debugExecute('PRAGMA user_version = 99');
    await store.close();

    store = await IsmChatSqliteStore.open(filePath());
    addTearDown(store.close);
    expect(await store.getValue('k'), isNull);
    await store.putValue('k', 'new');
    expect(await store.getValue('k'), 'new');
  });
}
