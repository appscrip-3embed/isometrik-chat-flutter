import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart';

/// Whether this platform can open the SQLite store.
const bool ismChatSqliteSupported = true;

/// Whether the SDK encrypts its database on this platform: Android and iOS.
bool get ismChatSqliteEncryptsHere => Platform.isAndroid || Platform.isIOS;

/// Whether the app bundles an SQLite that can encrypt: SQLite3MultipleCiphers,
/// selected in the app's `pubspec.yaml` (README, "Encrypt the local
/// database").
bool ismChatSqliteCanEncrypt() {
  try {
    final db = sqlite3.openInMemory();
    try {
      // Plain SQLite ignores the unknown pragma and returns no row.
      return db.select('PRAGMA cipher;').isNotEmpty;
    } finally {
      db.close();
    }
  } catch (_) {
    return false;
  }
}

/// Opens (or creates) the database file at [path], encrypted with [key]
/// (64 hex digits) when one is given. Call [prepareIsmChatSqliteFile] first.
///
/// Statements run on a background isolate, so disk work and SQLite never
/// block the UI isolate. The isolate stops when the database is closed.
QueryExecutor openIsmChatSqliteFile(String path, {String? key}) =>
    NativeDatabase.createInBackground(
      File(path),
      setup: (database) => _configure(database, key),
    );

/// A private in-memory database (tests).
QueryExecutor openIsmChatSqliteInMemory() =>
    NativeDatabase.memory(setup: _configure);

/// Runs on the database's isolate, once per connection.
void _configure(Database database, [String? key]) {
  // The key must come before anything reads the file.
  if (key != null) _applyKey(database, key);
  database
    // Readers never wait for the writer, and a write appends to the log
    // instead of rewriting pages.
    ..execute('PRAGMA journal_mode = WAL;')
    // Durable across app crashes; standard with WAL.
    ..execute('PRAGMA synchronous = NORMAL;')
    // Another connection (a second engine of the host app) holding the lock
    // waits briefly instead of failing at once.
    ..execute('PRAGMA busy_timeout = 5000;');
}

final RegExp _validKey = RegExp(r'^[0-9a-f]{64}$');

/// [key], checked because it is spliced into a statement.
String _checked(String key) {
  if (_validKey.hasMatch(key)) return key;
  throw ArgumentError.value('<hidden>', 'key', 'not 64 hex digits');
}

void _applyKey(Database database, String key) {
  _checked(key);
  database
    // Named, so a future change of SQLite3MultipleCiphers' default cipher
    // cannot make existing files unreadable.
    ..execute("PRAGMA cipher = 'chacha20';")
    // A raw 256-bit key: random, so it needs no slow password derivation.
    ..execute('PRAGMA key = "x\'$key\'";');
}

/// What [prepareIsmChatSqliteFile] did to the file.
enum IsmChatSqliteFileState {
  /// Usable as it is, or not created yet.
  ready,

  /// It was a plain database and is now encrypted with the key, data kept.
  encrypted,

  /// It could not be read (encrypted with a key that is gone, or for an
  /// app build without encryption) and was deleted; a new one is created.
  reset,
}

/// Makes the file at [path] match [key] before it is opened:
/// - A plain database is encrypted in place, keeping its data. A crash
///   midway rolls back to the plain file, which the next launch encrypts.
/// - A file that [key] cannot read is deleted. With a null [key], that is
///   any encrypted file. The server holds the history; only messages still
///   waiting to be sent are lost.
///
/// Runs on a short-lived isolate: encrypting a large file takes a while.
Future<IsmChatSqliteFileState> prepareIsmChatSqliteFile(
  String path,
  String? key,
) async {
  final file = File(path);
  if (!file.existsSync() || file.lengthSync() == 0) {
    // Nothing stored yet; clear leftovers of a file deleted by hand.
    _deleteFiles(path);
    return IsmChatSqliteFileState.ready;
  }
  final plain = _isPlainDatabase(file);
  if (key == null) {
    if (plain) return IsmChatSqliteFileState.ready;
    _deleteFiles(path);
    return IsmChatSqliteFileState.reset;
  }
  return Isolate.run(() => _prepareEncrypted(path, key, plain: plain));
}

IsmChatSqliteFileState _prepareEncrypted(
  String path,
  String key, {
  required bool plain,
}) {
  _checked(key);
  if (plain) {
    final db = sqlite3.open(path);
    try {
      db
        // The key cannot change while the log holds pages; this also folds
        // the log into the file.
        ..execute('PRAGMA journal_mode = DELETE;')
        ..execute("PRAGMA cipher = 'chacha20';")
        ..execute('PRAGMA rekey = "x\'$key\'";');
    } finally {
      db.close();
    }
  }
  final db = sqlite3.open(path);
  try {
    _applyKey(db, key);
    db.select('SELECT count(*) FROM sqlite_master;');
    return plain
        ? IsmChatSqliteFileState.encrypted
        : IsmChatSqliteFileState.ready;
  } on SqliteException catch (e) {
    // 26, SQLITE_NOTADB: not readable with this key.
    if (plain || e.resultCode != 26) rethrow;
  } finally {
    db.close();
  }
  _deleteFiles(path);
  return IsmChatSqliteFileState.reset;
}

/// Whether [file] starts like an unencrypted SQLite database. An encrypted
/// one starts with random bytes.
bool _isPlainDatabase(File file) {
  final raf = file.openSync();
  try {
    return String.fromCharCodes(raf.readSync(16)) == 'SQLite format 3\u0000';
  } finally {
    raf.closeSync();
  }
}

/// Deletes the database at [path] with its log and journal files. Close
/// every connection to it first.
Future<void> deleteIsmChatSqliteFile(String path) async => _deleteFiles(path);

void _deleteFiles(String path) {
  for (final suffix in const ['', '-wal', '-shm', '-journal']) {
    final file = File('$path$suffix');
    if (file.existsSync()) file.deleteSync();
  }
}

/// Creates the folder of the database file at [path] if it is missing
/// (Application Support does not exist yet on a fresh iOS or macOS install).
Future<void> prepareIsmChatSqliteDirectory(String path) async {
  await File(path).parent.create(recursive: true);
}
