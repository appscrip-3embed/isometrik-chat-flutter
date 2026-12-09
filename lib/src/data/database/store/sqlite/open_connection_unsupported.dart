import 'package:drift/drift.dart';

/// Whether this platform can open the SQLite store.
const bool ismChatSqliteSupported = false;

/// Not available on this platform; see [ismChatSqliteSupported].
QueryExecutor openIsmChatSqliteFile(String path) =>
    throw UnsupportedError('SQLite store is not available on this platform');

/// Not available on this platform; see [ismChatSqliteSupported].
QueryExecutor openIsmChatSqliteInMemory() =>
    throw UnsupportedError('SQLite store is not available on this platform');

/// Not available on this platform; see [ismChatSqliteSupported].
Future<void> prepareIsmChatSqliteDirectory(String path) async {}
