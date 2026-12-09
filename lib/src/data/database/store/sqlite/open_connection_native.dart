import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart';

/// Whether this platform can open the SQLite store.
const bool ismChatSqliteSupported = true;

/// Opens (or creates) the database file at [path].
///
/// Statements run on a background isolate, so disk work and SQLite never
/// block the UI isolate. The isolate stops when the database is closed.
QueryExecutor openIsmChatSqliteFile(String path) =>
    NativeDatabase.createInBackground(File(path), setup: _configure);

/// A private in-memory database (tests).
QueryExecutor openIsmChatSqliteInMemory() =>
    NativeDatabase.memory(setup: _configure);

/// Runs on the database's isolate, once per connection.
void _configure(Database database) {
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

/// Creates the folder of the database file at [path] if it is missing
/// (Application Support does not exist yet on a fresh iOS or macOS install).
Future<void> prepareIsmChatSqliteDirectory(String path) async {
  await File(path).parent.create(recursive: true);
}
