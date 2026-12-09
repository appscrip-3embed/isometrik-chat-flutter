// Opens the SQLite file. dart:ffi is not available on web, where the SDK
// keeps the Hive store.
export 'open_connection_unsupported.dart'
    if (dart.library.ffi) 'open_connection_native.dart';
