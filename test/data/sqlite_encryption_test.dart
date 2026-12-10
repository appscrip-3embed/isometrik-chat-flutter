import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/hive_store.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/db_key_store.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/open_connection.dart';
import 'package:sqlite3/sqlite3.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// Secure storage in memory, with a switch to make reads fail.
class _MemoryKeys extends IsmChatDbKeyStore {
  _MemoryKeys();

  final Map<String, String> values = {};
  int reads = 0;
  Exception? readError;

  @override
  Future<String?> read(String name) async {
    reads++;
    if (readError != null) throw readError!;
    return values[name];
  }

  @override
  Future<void> write(String name, String value) async => values[name] = value;
}

/// The encrypted SQLite file (Android and iOS, with SQLite3MultipleCiphers):
/// nothing readable on disk, existing files encrypted in place, and a lost
/// key or an unreadable key store never leaves the SDK without a database.
void main() {
  const secret = 'meet me at the north gate';
  late Directory dir;
  late String dbName;
  late _MemoryKeys keys;
  final opened = <IsmChatDBWrapper>[];

  setUp(() async {
    configureChatSdk();
    dir = await Directory.systemTemp.createTemp('ism_chat_encryption_');
    dbName = 'enc_${DateTime.now().microsecondsSinceEpoch}';
    keys = _MemoryKeys();
    IsmChatDbKeyStore.instance = keys;
    IsmChatDBWrapper.debugEncryptOnThisPlatform = true;
  });

  tearDown(() async {
    for (final db in opened) {
      await db.close();
    }
    opened.clear();
    IsmChatDbKeyStore.instance = const IsmChatDbKeyStore();
    IsmChatDBWrapper.debugEncryptOnThisPlatform = null;
    await resetChatSdk();
    await dir.delete(recursive: true);
  });

  String filePath() => '${dir.path}/$dbName.sqlite';

  Future<IsmChatDBWrapper> open() async {
    final db = await IsmChatDBWrapper.create(dbName, dir.path);
    opened.add(db);
    return db;
  }

  Future<void> close(IsmChatDBWrapper db) async {
    opened.remove(db);
    await db.close();
  }

  Future<IsmChatDBWrapper> openWithSecret() async {
    final db = await open();
    await db.saveConversation(
      conversation: directConversation(
        messages: {'1': message(sentAt: 1, body: secret, messageId: 'm1')},
      ),
    );
    return db;
  }

  Future<String?> storedSecret(IsmChatDBWrapper db) async =>
      (await db.getConversation(kDirectConversationId))?.messages?['1']?.body;

  /// The bytes of the database and its log, as text.
  String onDisk() => [
    for (final suffix in ['', '-wal'])
      if (File('${filePath()}$suffix').existsSync())
        latin1.decode(File('${filePath()}$suffix').readAsBytesSync()),
  ].join();

  bool startsPlain() => onDisk().startsWith('SQLite format 3\u0000');

  test('runs on the cipher build (this package selects it for its tests)', () {
    expect(ismChatSqliteCanEncrypt(), isTrue);
  });

  test('a new database is encrypted on disk and reads back', () async {
    var db = await openWithSecret();
    expect(db.isEncrypted, isTrue);
    expect(db.storeName, 'sqlite');
    expect(keys.values['db_key_$dbName'], matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(onDisk(), isNot(contains(secret)));
    expect(startsPlain(), isFalse);

    await close(db);
    expect(onDisk(), isNot(contains(secret)));
    // Plain SQLite, or the wrong key, cannot read it.
    final raw = sqlite3.open(filePath());
    addTearDown(raw.close);
    expect(
      () => raw.select('SELECT count(*) FROM sqlite_master'),
      throwsA(isA<SqliteException>().having((e) => e.resultCode, 'code', 26)),
    );

    db = await open();
    expect(db.isEncrypted, isTrue);
    expect(await storedSecret(db), secret);
  });

  test('an existing plain database is encrypted in place, data kept', () async {
    IsmChatDBWrapper.debugEncryptOnThisPlatform = false;
    var db = await openWithSecret();
    await db.saveConversation(
      conversation: directConversation(
        messages: {'2': message(sentAt: 2, body: 'unsent', messageId: '')},
      ),
      dbBox: IsmChatDbBox.pending,
    );
    expect(db.isEncrypted, isFalse);
    await close(db);
    expect(startsPlain(), isTrue);
    expect(onDisk(), contains(secret));
    expect(keys.reads, 0);

    IsmChatDBWrapper.debugEncryptOnThisPlatform = true;
    db = await open();
    expect(db.isEncrypted, isTrue);
    expect(await storedSecret(db), secret);
    final pending = await db.getAllPendingMessagesByConversation();
    expect(
      [for (final m in pending[kDirectConversationId]!.values) m.body],
      ['unsent'],
    );
    await close(db);
    expect(startsPlain(), isFalse);
    expect(onDisk(), isNot(contains(secret)));
  });

  test('a lost key starts a new database instead of failing', () async {
    var db = await openWithSecret();
    await close(db);
    final oldKey = keys.values.remove('db_key_$dbName');

    db = await open();
    expect(db.isEncrypted, isTrue);
    expect(keys.values['db_key_$dbName'], isNot(oldKey));
    expect(await storedSecret(db), isNull);
    // And it works.
    await db.saveConversation(conversation: directConversation());
    expect(await db.getConversation(kDirectConversationId), isNotNull);
  });

  test('a key store that cannot be read leaves the file alone', () async {
    var db = await openWithSecret();
    await close(db);
    final before = File(filePath()).readAsBytesSync();

    keys.readError = Exception('Keychain locked');
    db = await open();
    // As for any SQLite failure before Hive's data was moved: Hive, this
    // session only.
    expect(db.storeName, 'hive');
    expect(db.isEncrypted, isFalse);
    await close(db);
    expect(File(filePath()).readAsBytesSync(), before);
    expect(keys.values, hasLength(1));

    keys.readError = null;
    db = await open();
    expect(db.storeName, 'sqlite');
    expect(await storedSecret(db), secret);
  });

  test(
    'desktop and web keep a plain file and never touch the key store',
    () async {
      IsmChatDBWrapper.debugEncryptOnThisPlatform = false;
      final db = await openWithSecret();
      expect(db.isEncrypted, isFalse);
      await close(db);
      expect(startsPlain(), isTrue);
      expect(keys.reads, 0);
    },
  );

  test(
    'an encrypted file in a build that cannot decrypt starts over',
    () async {
      final db = await openWithSecret();
      await close(db);

      expect(
        await prepareIsmChatSqliteFile(filePath(), null),
        IsmChatSqliteFileState.reset,
      );
      expect(File(filePath()).existsSync(), isFalse);
      expect(File('${filePath()}-wal').existsSync(), isFalse);
    },
  );

  /// The Hive file of the conversations, found by [seedHive]. Hive keeps
  /// one home folder per process, so it is not always under [dir].
  late String hiveFile;

  /// An install of an SDK version before SQLite, holding [secret].
  Future<void> seedHive() async {
    final legacy = await IsmChatHiveStore.open(
      dbName,
      path: '${dir.path}/$dbName',
    );
    await legacy.debugPutRawConversation(
      kDirectConversationId,
      directConversation(
        messages: {'1': message(sentAt: 1, body: secret, messageId: 'm1')},
      ).toJson(),
    );
    hiveFile = Hive.lazyBox<String>('${dbName}_conversation').path!;
  }

  /// The bytes of the Hive conversations file, as text.
  String hiveOnDisk() => File(hiveFile).existsSync()
      ? latin1.decode(File(hiveFile).readAsBytesSync())
      : '';

  test('an upgrade from Hive moves into the encrypted file and deletes the '
      'plain copy right away', () async {
    await seedHive();
    expect(hiveOnDisk(), contains(secret));

    final db = await open();
    expect(db.isEncrypted, isTrue);
    expect(await storedSecret(db), secret);
    await close(db);
    expect(hiveOnDisk(), isNot(contains(secret)));
    expect(onDisk(), isNot(contains(secret)));
  });

  test('turning encryption on later deletes the Hive copy a plain install '
      'kept', () async {
    await seedHive();
    IsmChatDBWrapper.debugEncryptOnThisPlatform = false;
    var db = await open();
    await close(db);
    // Kept as a fallback (14 days) while the store is plain.
    expect(hiveOnDisk(), contains(secret));

    IsmChatDBWrapper.debugEncryptOnThisPlatform = true;
    db = await open();
    expect(await storedSecret(db), secret);
    await close(db);
    expect(hiveOnDisk(), isNot(contains(secret)));
    expect(onDisk(), isNot(contains(secret)));
  });

  group('IsmChatDbKeyStore.keyFor', () {
    test('creates a random 256-bit key once and keeps it', () async {
      final first = await keys.keyFor('a');
      expect(first, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(await keys.keyFor('a'), first);
      expect(await keys.keyFor('b'), isNot(first));
    });

    test('replaces a stored value that is not a key', () async {
      keys.values['db_key_a'] = "x'; DROP TABLE messages; --";
      final key = await keys.keyFor('a');
      expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(keys.values['db_key_a'], key);
    });

    test('makes no new key when the store cannot be read', () async {
      keys.readError = Exception('Keystore unavailable');
      await expectLater(keys.keyFor('a'), throwsException);
      expect(keys.values, isEmpty);
    });
  });
}
