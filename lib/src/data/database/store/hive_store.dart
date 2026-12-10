import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/local_store.dart';

/// The Hive (BoxCollection) store of earlier SDK versions.
///
/// Still the store on web (IndexedDB). On the other platforms it is only
/// opened to migrate an older install to SQLite, and to keep Hive's
/// process-wide home path where earlier versions set it (see [open]).
///
/// Each conversation is one JSON document holding all its messages, so
/// [IsmChatMessageScope] is ignored: reads always load the whole document.
class IsmChatHiveStore implements IsmChatLocalStore {
  IsmChatHiveStore._(
    this._collection,
    this._userBox,
    this._conversationBox,
    this._pendingBox,
  );

  static const String _userBoxName = 'user';
  static const String _conversationBoxName = 'conversation';
  static const String _pendingBoxName = 'pending';

  final BoxCollection _collection;
  final CollectionBox<String> _userBox;
  final CollectionBox<String> _conversationBox;
  final CollectionBox<Map<dynamic, dynamic>> _pendingBox;

  /// Opens the collection exactly as SDK versions before the SQLite store
  /// did, so it finds the same files.
  ///
  /// The first `BoxCollection.open` in a process also sets Hive's home path
  /// for every later box, the host app's included. Opening it at the same
  /// point as before keeps a host app that uses Hive finding its own boxes.
  ///
  /// [path] is ignored on web (IndexedDB).
  static Future<IsmChatHiveStore> open(String dbName, {String? path}) async {
    final collection = await BoxCollection.open(dbName, {
      _userBoxName,
      _conversationBoxName,
      _pendingBoxName,
    }, path: kIsWeb ? null : path);
    final boxes = await Future.wait<Object>([
      collection.openBox<String>(_userBoxName),
      collection.openBox<String>(_conversationBoxName),
      collection.openBox<Map<dynamic, dynamic>>(_pendingBoxName),
    ]);
    return IsmChatHiveStore._(
      collection,
      boxes[0] as CollectionBox<String>,
      boxes[1] as CollectionBox<String>,
      boxes[2] as CollectionBox<Map<dynamic, dynamic>>,
    );
  }

  @override
  String get name => 'hive';

  @override
  Future<bool> hasConversation(String conversationId) async =>
      await _conversationBox.get(conversationId) != null;

  @override
  Future<IsmChatStoredConversation> read(
    String conversationId, {
    required IsmChatDbBox box,
    IsmChatMessageScope scope = IsmChatMessageScope.all,
    bool forUpdate = false,
  }) async {
    switch (box) {
      case IsmChatDbBox.main:
        final raw = await _conversationBox.get(conversationId);
        if (raw == null || raw.isEmpty) {
          return const IsmChatStoredConversation(null);
        }
        final decoded = await IsmChatStoreCodec.decodeAll([raw]);
        return IsmChatStoredConversation(
          IsmChatStoreCodec.conversationFrom(decoded.first, conversationId),
        );
      case IsmChatDbBox.pending:
        final raw = await _pendingBox.get(conversationId);
        if (raw == null || raw.isEmpty) {
          return const IsmChatStoredConversation(null);
        }
        return IsmChatStoredConversation(
          IsmChatConversationModel(
            conversationId: conversationId,
            // One bad row is skipped, as everywhere else.
            messages: raw.messageMap,
          ),
        );
    }
  }

  @override
  Future<List<IsmChatConversationModel>> readAll() async {
    final keys = await _conversationBox.getAllKeys();
    if (keys.isEmpty) return [];
    final raws = await _conversationBox.getAll(keys);
    // One unreadable row must not empty the whole chat list. Bad rows are
    // skipped (and logged), never deleted.
    final decoded = await IsmChatStoreCodec.decodeAll(raws);
    final result = <IsmChatConversationModel>[];
    for (var i = 0; i < raws.length; i++) {
      final raw = raws[i];
      if (raw == null || raw.isEmpty) continue;
      final conversation = IsmChatStoreCodec.conversationFrom(
        decoded[i],
        i < keys.length ? keys[i] : '',
      );
      if (conversation != null) result.add(conversation);
    }
    return result;
  }

  /// Same as [readAll]: a Hive document cannot be read in part.
  @override
  Future<List<IsmChatConversationModel>> readSummaries() => readAll();

  @override
  Future<void> write(
    String conversationId,
    IsmChatConversationModel next, {
    required IsmChatDbBox box,
    IsmChatStoredConversation? previous,
  }) async {
    switch (box) {
      case IsmChatDbBox.main:
        await _conversationBox.put(conversationId, next.toJson());
      case IsmChatDbBox.pending:
        await _pendingBox.put(conversationId, {
          for (final entry in (next.messages ?? const {}).entries)
            entry.key: entry.value.toJson(),
        });
    }
  }

  @override
  Future<void> delete(String conversationId, IsmChatDbBox box) async {
    switch (box) {
      case IsmChatDbBox.main:
        await _conversationBox.delete(conversationId);
      case IsmChatDbBox.pending:
        await _pendingBox.delete(conversationId);
    }
  }

  @override
  Future<Map<String, IsmChatMessages>> readPending() async {
    final keys = await _pendingBox.getAllKeys();
    if (keys.isEmpty) return {};
    final values = await _pendingBox.getAll(keys);
    final result = <String, IsmChatMessages>{};
    for (var i = 0; i < keys.length && i < values.length; i++) {
      final raw = values[i];
      if (raw == null || raw.isEmpty) continue;
      try {
        final messages = raw.messageMap;
        if (messages.isNotEmpty) result[keys[i]] = messages;
      } catch (e, st) {
        IsmChatLog.error(
          'IsmChat DB: skipped unreadable pending ${keys[i]}: $e',
          st,
        );
      }
    }
    return result;
  }

  @override
  Future<String?> getValue(String key) => _userBox.get(key);

  @override
  Future<List<String?>> getValues(List<String> keys) =>
      keys.isEmpty ? Future.value(const []) : _userBox.getAll(keys);

  @override
  Future<List<String>> getKeys() => _userBox.getAllKeys();

  @override
  Future<void> putValue(String key, String value) => _userBox.put(key, value);

  @override
  Future<void> deleteValues(Iterable<String> keys) async {
    final list = keys.toList();
    if (list.isNotEmpty) await _userBox.deleteAll(list);
  }

  @override
  Future<void> clearValues() => _userBox.clear();

  @override
  Future<void> clear() async {
    await _wipe(_userBox, _userBoxName);
    await _wipe(_conversationBox, _conversationBoxName);
    await _wipe(_pendingBox, _pendingBoxName);
  }

  /// Name of a box of this collection in Hive's registry.
  String _hiveName(String box) => '${_collection.name}_$box';

  /// Empties [box] on disk, not just in its index.
  ///
  /// CollectionBox.clear() only appends "deleted" records: the old values
  /// stay readable in the file until Hive compacts it. Clearing the box
  /// itself truncates the file. (On web the boxes are not in Hive's
  /// registry; the collection clears IndexedDB.)
  Future<void> _wipe<T>(CollectionBox<T> box, String name) async {
    await box.getAllKeys(); // Opens the box on first use.
    if (Hive.isBoxOpen(_hiveName(name))) {
      await Hive.lazyBox<T>(_hiveName(name)).clear();
    } else {
      await box.clear();
    }
  }

  @override
  Future<void> close() async {
    // BoxCollection.close() does not wait for its boxes: their files are
    // still being released after it returns, and deleting or reopening them
    // then fails. Close the boxes here and wait; the collection then has
    // nothing left to close. (On web the boxes are not in Hive's registry,
    // and only the collection is closed.)
    Future<void> closeBox<T>(String name) async {
      if (Hive.isBoxOpen(_hiveName(name))) {
        await Hive.lazyBox<T>(_hiveName(name)).close();
      }
    }

    await Future.wait([
      closeBox<String>(_userBoxName),
      closeBox<String>(_conversationBoxName),
      closeBox<Map<dynamic, dynamic>>(_pendingBoxName),
    ]);
    _collection.close();
  }

  // ------------------------------------------------- raw access (migration)

  /// Ids of the stored conversations, sorted.
  Future<List<String>> conversationIds() async =>
      (await _conversationBox.getAllKeys())..sort();

  /// The stored JSON document of one conversation, messages included.
  Future<String?> rawConversation(String conversationId) =>
      _conversationBox.get(conversationId);

  /// Ids of conversations with unsent messages, sorted.
  Future<List<String>> pendingConversationIds() async =>
      (await _pendingBox.getAllKeys())..sort();

  /// Unsent messages of one conversation: storage key to message JSON.
  Future<Map<dynamic, dynamic>?> rawPending(String conversationId) =>
      _pendingBox.get(conversationId);

  /// Stores [raw] as the document of [conversationId], for tests that plant
  /// a corrupt row or an older install.
  @visibleForTesting
  Future<void> debugPutRawConversation(String conversationId, String raw) =>
      _conversationBox.put(conversationId, raw);

  /// Stores [raw] as the unsent messages of [conversationId], for tests.
  @visibleForTesting
  Future<void> debugPutRawPending(
    String conversationId,
    Map<dynamic, dynamic> raw,
  ) => _pendingBox.put(conversationId, raw);

  /// Whether nothing at all is stored.
  Future<bool> get isEmpty async =>
      (await _conversationBox.getAllKeys()).isEmpty &&
      (await _pendingBox.getAllKeys()).isEmpty &&
      (await _userBox.getAllKeys()).isEmpty;
}
