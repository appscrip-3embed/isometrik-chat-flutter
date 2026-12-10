import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the random key of the encrypted SQLite file in the platform's
/// secure storage: the iOS Keychain and the Android Keystore.
///
/// The SDK's entries live apart from the app's own, so an app that clears
/// its secure storage (often done at logout) does not delete the key.
class IsmChatDbKeyStore {
  const IsmChatDbKeyStore();

  /// The store in use (internal to the SDK). Tests replace it.
  static IsmChatDbKeyStore instance = const IsmChatDbKeyStore();

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    // Readable after the first unlock since boot, so pushes handled in the
    // background while the phone is locked can still open the database.
    // Never copied to backups or another device.
    iOptions: IOSOptions(
      accountName: 'isometrik_chat_db',
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    aOptions: AndroidOptions(storageNamespace: 'isometrik_chat_db'),
  );

  static final RegExp _validKey = RegExp(r'^[0-9a-f]{64}$');

  /// Reads the value stored under [name]; null when there is none.
  Future<String?> read(String name) => _storage.read(key: name);

  /// Stores [value] under [name].
  Future<void> write(String name, String value) =>
      _storage.write(key: name, value: value);

  /// The key of the database named [name] as 64 hex digits, created on first
  /// use.
  ///
  /// Throws when secure storage cannot be read (for example, iOS before the
  /// first unlock). No new key is made then: that would replace the one the
  /// database was encrypted with.
  Future<String> keyFor(String name) async {
    final storageName = 'db_key_$name';
    final stored = await read(storageName);
    if (stored != null && _validKey.hasMatch(stored)) return stored;
    final random = Random.secure();
    final key = [
      for (var i = 0; i < 32; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    await write(storageName, key);
    // Whatever was stored last wins, should two engines create one at once.
    final saved = await read(storageName);
    return saved != null && _validKey.hasMatch(saved) ? saved : key;
  }
}
