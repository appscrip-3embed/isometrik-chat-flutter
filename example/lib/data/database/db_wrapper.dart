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

  static const String _webDeviceIdKey = 'webDeviceId';

  /// A random id for this browser, created once and kept across logins.
  ///
  /// The SDK registers one push token per `deviceId`, so every browser needs
  /// its own id. A shared one would let one browser's logout remove
  /// another's token.
  Future<String> webDeviceId() async {
    final saved = await userDetailsBox.get(_webDeviceIdKey);
    if (saved != null && saved.isNotEmpty) return saved;
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await userDetailsBox.put(_webDeviceIdKey, id);
    return id;
  }

  /// delete chat object box
  Future<void> deleteChatLocalDb() async {
    // The device id belongs to the browser, not the user.
    final webDeviceId = await userDetailsBox.get(_webDeviceIdKey);
    await userDetailsBox.clear();
    if (webDeviceId != null) {
      await userDetailsBox.put(_webDeviceIdKey, webDeviceId);
    }
    IsmChatLog.success('[CLEARED] - All entries are removed from database');
  }
}
