import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:path_provider/path_provider.dart';

/// Create this in the apps main function.

class DBWrapper {
  DBWrapper._create(this.collection);

  /// The Store of this presenter.
  late final BoxCollection collection;

  static const String _userBox = 'userData';

  /// A Box of user Details.
  late final CollectionBox<String> userDetailsBox;

  Future<void> _createBox() async {
    var data = await collection.openBox<String>(_userBox);
    var boxes = data;
    userDetailsBox = boxes;
  }

  static Future<DBWrapper> create([String? databaseName]) async {
    final dbName = databaseName ?? 'isometrik_chat_flutter_example';
    Directory? directory;

    if (!kIsWeb) {
      directory = await getApplicationDocumentsDirectory();
    }
    final collection = await BoxCollection.open(
      dbName,
      {_userBox},
      path: directory != null ? '${directory.path}/$dbName' : null,
    );

    var instance = DBWrapper._create(collection);
    await instance._createBox();
    return instance;
  }

  /// Stored under its first name, so browsers keep the id they already have.
  static const String _deviceIdKey = 'webDeviceId';

  /// A random id for this install (or browser), created once and kept across
  /// logins. A new install, or cleared app data, gets a new one.
  ///
  /// The SDK registers one push token per `deviceId`, so every device needs
  /// its own id. A shared one would let one device's logout remove
  /// another's token.
  Future<String> installDeviceId() async {
    final saved = await userDetailsBox.get(_deviceIdKey);
    if (saved != null && saved.isNotEmpty) return saved;
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await userDetailsBox.put(_deviceIdKey, id);
    return id;
  }

  /// delete chat object box
  Future<void> deleteChatLocalDb() async {
    // The device id belongs to the install, not the user.
    final deviceId = await userDetailsBox.get(_deviceIdKey);
    await userDetailsBox.clear();
    if (deviceId != null) {
      await userDetailsBox.put(_deviceIdKey, deviceId);
    }
    IsmChatLog.success('[CLEARED] - All entries are removed from database');
  }
}
