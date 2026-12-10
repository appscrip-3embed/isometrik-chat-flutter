import 'package:drift/drift.dart';

/// Whether this platform can open the SQLite store.
const bool ismChatSqliteSupported = false;

/// Not available on this platform; see [ismChatSqliteSupported].
bool get ismChatSqliteEncryptsHere => false;

/// Not available on this platform; see [ismChatSqliteSupported].
bool ismChatSqliteCanEncrypt() => false;

/// Not available on this platform; see [ismChatSqliteSupported].
QueryExecutor openIsmChatSqliteFile(String path, {String? key}) =>
    throw UnsupportedError('SQLite store is not available on this platform');

/// Not available on this platform; see [ismChatSqliteSupported].
QueryExecutor openIsmChatSqliteInMemory() =>
    throw UnsupportedError('SQLite store is not available on this platform');

/// What `prepareIsmChatSqliteFile` did to the file.
enum IsmChatSqliteFileState { ready, encrypted, reset }

/// Not available on this platform; see [ismChatSqliteSupported].
Future<IsmChatSqliteFileState> prepareIsmChatSqliteFile(
  String path,
  String? key,
) async => IsmChatSqliteFileState.ready;

/// Not available on this platform; see [ismChatSqliteSupported].
Future<void> deleteIsmChatSqliteFile(String path) async {}

/// Not available on this platform; see [ismChatSqliteSupported].
Future<void> prepareIsmChatSqliteDirectory(String path) async {}
