import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift/remote.dart' show DriftRemoteException;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/local_store.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/chat_database.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/open_connection.dart';

/// One message row as it is written, for imports.
class IsmChatSqliteMessageRow {
  const IsmChatSqliteMessageRow({
    required this.storageKey,
    required this.payload,
    this.messageId,
    this.meetingId,
    this.sentAt = 0,
  });

  /// The row for [message] stored under [storageKey].
  factory IsmChatSqliteMessageRow.of(
    String storageKey,
    IsmChatMessageModel message,
  ) => IsmChatSqliteMessageRow(
    storageKey: storageKey,
    payload: message.toJson(),
    messageId: message.messageId,
    meetingId: message.meetingId,
    sentAt: message.sentAt,
  );

  final String storageKey;
  final String payload;
  final String? messageId;
  final String? meetingId;
  final int sentAt;

  MessagesCompanion _companion(int box, String conversationId) {
    final id = messageId?.trim() ?? '';
    final meeting = meetingId ?? '';
    return MessagesCompanion.insert(
      box: box,
      conversationId: conversationId,
      storageKey: storageKey,
      messageId: Value(id.isEmpty ? null : id),
      meetingId: Value(meeting.isEmpty ? null : meeting),
      sentAt: Value(sentAt),
      payload: payload,
    );
  }
}

/// What [IsmChatSqliteStore.read] loaded, to save only the changes.
class _Snapshot {
  _Snapshot(this.summary, this.payloads);

  /// The stored conversation JSON; null when nothing was stored.
  final String? summary;

  /// Stored JSON of each loaded message, by storage key.
  final Map<String, String> payloads;
}

/// The SQLite store (drift), used on every platform but web.
///
/// Conversations and messages are separate rows, so a new message, a receipt
/// or a list sync reads and writes only the rows it touches instead of the
/// conversation's whole history. Every write is one transaction.
class IsmChatSqliteStore implements IsmChatLocalStore {
  IsmChatSqliteStore(this._db);

  /// Opens the database file at [path] (created if missing) and checks that
  /// it is usable. Throws when it is not.
  ///
  /// With a [key] (64 hex digits) the file is encrypted: a plain file is
  /// encrypted in place, and one the key cannot read is replaced by a new
  /// one (see [prepareIsmChatSqliteFile]).
  static Future<IsmChatSqliteStore> open(String path, {String? key}) async {
    await prepareIsmChatSqliteDirectory(path);
    switch (await prepareIsmChatSqliteFile(path, key)) {
      case IsmChatSqliteFileState.encrypted:
        IsmChatLog.success('[ENCRYPTED] - IsmChat database, data kept');
      case IsmChatSqliteFileState.reset:
        IsmChatLog.error(
          key == null
              ? 'IsmChat DB: the stored database is encrypted, but this app '
                    'build cannot read it (sqlite3mc missing from pubspec.yaml); '
                    'starting a new one. Chats reload from the server.'
              : 'IsmChat DB: the stored database cannot be read with this '
                    "device's key (restored from a backup?); starting a new "
                    'one. Chats reload from the server.',
        );
      case IsmChatSqliteFileState.ready:
        break;
    }
    try {
      return await _opened(
        IsmChatSqliteDatabase(openIsmChatSqliteFile(path, key: key)),
      );
    } catch (e) {
      if (!_isNewerSchema(e)) rethrow;
      // The app went back to an older build. Its cache cannot be read here,
      // and failing would leave the app without one until it updates.
      IsmChatLog.error(
        '$e; starting a new database. Chats reload from the server.',
      );
      await deleteIsmChatSqliteFile(path);
      return _opened(
        IsmChatSqliteDatabase(openIsmChatSqliteFile(path, key: key)),
      );
    }
  }

  /// Whether [error] is, or wraps, an [IsmChatNewerSchemaException]. Errors
  /// raised while drift opens the file come back across its isolate wrapped.
  static bool _isNewerSchema(Object error) => switch (error) {
    IsmChatNewerSchemaException() => true,
    DriftRemoteException(:final remoteCause) => _isNewerSchema(remoteCause),
    _ => false,
  };

  /// A private in-memory database, for tests.
  static Future<IsmChatSqliteStore> openInMemory() =>
      _opened(IsmChatSqliteDatabase(openIsmChatSqliteInMemory()));

  static Future<IsmChatSqliteStore> _opened(IsmChatSqliteDatabase db) async {
    final store = IsmChatSqliteStore(db);
    try {
      // drift opens lazily; open now so a broken file fails here, once.
      await db.customSelect('SELECT 1').get();
    } catch (_) {
      await store.close();
      rethrow;
    }
    return store;
  }

  final IsmChatSqliteDatabase _db;

  static const int _mainBox = 0;
  static const int _pendingBox = 1;

  /// Most keys bound in one statement.
  static const int _chunkSize = 500;

  static int _boxId(IsmChatDbBox box) =>
      box == IsmChatDbBox.main ? _mainBox : _pendingBox;

  @override
  String get name => 'sqlite';

  @override
  Future<bool> hasConversation(String conversationId) async {
    final row =
        await (_db.selectOnly(_db.conversations)
              ..addColumns([_db.conversations.id])
              ..where(_db.conversations.id.equals(conversationId))
              ..limit(1))
            .getSingleOrNull();
    return row != null;
  }

  @override
  Future<IsmChatStoredConversation> read(
    String conversationId, {
    required IsmChatDbBox box,
    IsmChatMessageScope scope = IsmChatMessageScope.all,
    bool forUpdate = false,
  }) async {
    String? summary;
    if (box == IsmChatDbBox.main) {
      summary = (await (_db.select(
        _db.conversations,
      )..where((t) => t.id.equals(conversationId))).getSingleOrNull())?.payload;
      if (summary == null) {
        return IsmChatStoredConversation(
          null,
          forUpdate ? _Snapshot(null, const {}) : null,
        );
      }
    }

    final rows = [...await _messageRows(_boxId(box), conversationId, scope)];
    final decoded = [
      ...await IsmChatStoreCodec.decodeAll([summary, ...rows.map(_payload)]),
    ];
    if (box == IsmChatDbBox.main && !scope.loadsAll) {
      await _addFirstRowForDetailsUpdate(
        conversationId,
        decoded.first,
        rows,
        decoded,
      );
    }

    final messages = <String, Object?>{
      for (var i = 0; i < rows.length; i++) rows[i].storageKey: decoded[i + 1],
    };
    final snapshot = forUpdate
        ? _Snapshot(summary, {
            for (final row in rows) row.storageKey: row.payload,
          })
        : null;

    if (box == IsmChatDbBox.pending) {
      // Unsent messages "exist" while any row does, loaded or not.
      if (rows.isEmpty &&
          (scope.loadsAll || !await _hasRows(_pendingBox, conversationId))) {
        return IsmChatStoredConversation(null, snapshot);
      }
      return IsmChatStoredConversation(
        IsmChatConversationModel(
          conversationId: conversationId,
          messages: messages.messageMap,
        ),
        snapshot,
      );
    }

    final map = decoded.first;
    if (map is Map<String, dynamic>) map['messages'] = messages;
    return IsmChatStoredConversation(
      IsmChatStoreCodec.conversationFrom(map, conversationId),
      snapshot,
    );
  }

  static String _payload(MessageRow row) => row.payload;

  Future<bool> _hasRows(int box, String conversationId) async {
    final row =
        await (_db.selectOnly(_db.messages)
              ..addColumns([_db.messages.storageKey])
              ..where(
                _db.messages.box.equals(box) &
                    _db.messages.conversationId.equals(conversationId),
              )
              ..limit(1))
            .getSingleOrNull();
    return row != null;
  }

  /// Rows of one conversation in [scope], in stored (rowid) order.
  Future<List<MessageRow>> _messageRows(
    int box,
    String conversationId,
    IsmChatMessageScope scope,
  ) async {
    if (scope.loadsNone) return [];
    final query = _db.select(_db.messages)
      ..where((t) {
        final inConversation =
            t.box.equals(box) & t.conversationId.equals(conversationId);
        if (scope.loadsAll) return inConversation;
        return inConversation &
            [
              if (scope.storageKeys.isNotEmpty)
                t.storageKey.isIn(scope.storageKeys),
              if (scope.messageIds.isNotEmpty)
                t.messageId.isIn(scope.messageIds),
              if (scope.meetingIds.isNotEmpty)
                t.meetingId.isIn(scope.meetingIds),
            ].reduce((a, b) => a | b);
      })
      ..orderBy([(t) => OrderingTerm.asc(t.rowId)]);
    return query.get();
  }

  /// `IsmChatConversationModel.fromMap` rebuilds the preview of a chat whose
  /// last action is `conversationDetailsUpdated` from the first message of
  /// its map. A partial read adds that row (first in rowid order) so the
  /// model comes out the same as from a full read.
  Future<void> _addFirstRowForDetailsUpdate(
    String conversationId,
    Object? summary,
    List<MessageRow> rows,
    List<Object?> decoded,
  ) async {
    if (!_isDetailsUpdate(summary)) return;
    final first =
        await (_db.select(_db.messages)
              ..where(
                (t) =>
                    t.box.equals(_mainBox) &
                    t.conversationId.equals(conversationId),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.rowId)])
              ..limit(1))
            .getSingleOrNull();
    if (first == null ||
        rows.any((row) => row.storageKey == first.storageKey)) {
      return;
    }
    rows.insert(0, first);
    decoded.insert(1, IsmChatStoreCodec.decodeOrNull(first.payload));
  }

  static bool _isDetailsUpdate(Object? summary) {
    if (summary is! Map) return false;
    final last = summary['lastMessageDetails'];
    return last is Map &&
        last['action'] == IsmChatActionEvents.conversationDetailsUpdated.name;
  }

  @override
  Future<List<IsmChatConversationModel>> readAll() async {
    final conversations = await (_db.select(
      _db.conversations,
    )..orderBy([(t) => OrderingTerm.asc(t.rowId)])).get();
    if (conversations.isEmpty) return [];
    final rows =
        await (_db.select(_db.messages)
              ..where((t) => t.box.equals(_mainBox))
              ..orderBy([(t) => OrderingTerm.asc(t.rowId)]))
            .get();
    return _build(conversations, rows);
  }

  @override
  Future<List<IsmChatConversationModel>> readSummaries() async {
    final conversations = await (_db.select(
      _db.conversations,
    )..orderBy([(t) => OrderingTerm.asc(t.rowId)])).get();
    if (conversations.isEmpty) return [];
    // The row each preview points at, and the first row of chats whose last
    // action is a details update (see _addFirstRowForDetailsUpdate).
    // One index lookup per conversation for each part; ordered by rowid so
    // each conversation's rows keep their stored order.
    final rows = await _db
        .customSelect(
          '''
SELECT m.*, m.rowid AS position FROM conversations c
JOIN messages m ON m.box = 0 AND m.conversation_id = c.id
  AND m.message_id = trim(json_extract(c.payload, '\$.lastMessageDetails.messageId'))
UNION
SELECT m.*, m.rowid AS position FROM conversations c
JOIN messages m ON m.rowid = (
  SELECT min(f.rowid) FROM messages f
  WHERE f.box = 0 AND f.conversation_id = c.id
)
WHERE json_extract(c.payload, '\$.lastMessageDetails.action') = ?
ORDER BY position''',
          variables: [
            Variable.withString(
              IsmChatActionEvents.conversationDetailsUpdated.name,
            ),
          ],
          readsFrom: {_db.messages, _db.conversations},
        )
        .map((row) => _db.messages.map(row.data))
        .get();
    return _build(conversations, rows);
  }

  /// Decodes conversations with their [rows], grouped in rowid order.
  Future<List<IsmChatConversationModel>> _build(
    List<ConversationRow> conversations,
    List<MessageRow> rows,
  ) async {
    final decoded = await IsmChatStoreCodec.decodeAll([
      ...conversations.map((c) => c.payload),
      ...rows.map(_payload),
    ]);
    final byConversation = <String, Map<String, Object?>>{};
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      (byConversation[row.conversationId] ??= {})[row.storageKey] =
          decoded[conversations.length + i];
    }
    final result = <IsmChatConversationModel>[];
    for (var i = 0; i < conversations.length; i++) {
      final id = conversations[i].id;
      final map = decoded[i];
      if (map is Map<String, dynamic>) {
        map['messages'] = byConversation[id] ?? <String, Object?>{};
      }
      final conversation = IsmChatStoreCodec.conversationFrom(map, id);
      if (conversation != null) result.add(conversation);
    }
    return result;
  }

  @override
  Future<void> write(
    String conversationId,
    IsmChatConversationModel next, {
    required IsmChatDbBox box,
    IsmChatStoredConversation? previous,
  }) {
    final boxId = _boxId(box);
    final snapshot = previous?.snapshot;
    final loaded = snapshot is _Snapshot ? snapshot : null;
    final nextMessages = next.messages ?? const <String, IsmChatMessageModel>{};

    // Encode before the transaction: it holds the write lock.
    String? summary;
    if (box == IsmChatDbBox.main) {
      final json = jsonEncode(IsmChatStoreCodec.summaryMapOf(next));
      if (loaded?.summary != json) summary = json;
    }
    final upserts = <IsmChatSqliteMessageRow>[];
    final deletes = <String>[];
    if (loaded == null) {
      for (final entry in nextMessages.entries) {
        upserts.add(IsmChatSqliteMessageRow.of(entry.key, entry.value));
      }
    } else {
      // Compared by JSON, not identity: callers may edit a loaded message
      // in place (receipts do) and hand the same object back.
      for (final entry in nextMessages.entries) {
        final row = IsmChatSqliteMessageRow.of(entry.key, entry.value);
        if (row.payload != loaded.payloads[entry.key]) upserts.add(row);
      }
      for (final key in loaded.payloads.keys) {
        if (!nextMessages.containsKey(key)) deletes.add(key);
      }
    }
    if (summary == null &&
        upserts.isEmpty &&
        deletes.isEmpty &&
        loaded != null) {
      return Future.value();
    }

    return _db.transaction(() async {
      if (loaded == null) {
        // A full save replaces every stored message of the conversation.
        await (_db.delete(_db.messages)..where(
              (t) =>
                  t.box.equals(boxId) & t.conversationId.equals(conversationId),
            ))
            .go();
      }
      await _db.batch((batch) {
        if (summary != null) {
          batch.insert(
            _db.conversations,
            ConversationsCompanion.insert(
              id: conversationId,
              lastMessageAt: Value(next.lastMessageSentAt ?? 0),
              payload: summary,
            ),
            onConflict: DoUpdate(
              (_) => ConversationsCompanion(
                lastMessageAt: Value(next.lastMessageSentAt ?? 0),
                payload: Value(summary!),
              ),
            ),
          );
        }
        for (var i = 0; i < deletes.length; i += _chunkSize) {
          final keys = deletes.sublist(
            i,
            i + _chunkSize > deletes.length ? deletes.length : i + _chunkSize,
          );
          batch.deleteWhere(
            _db.messages,
            (t) =>
                t.box.equals(boxId) &
                t.conversationId.equals(conversationId) &
                t.storageKey.isIn(keys),
          );
        }
        // Upsert keeps the rowid, so an edited message keeps its place.
        if (upserts.isNotEmpty) {
          batch.insertAllOnConflictUpdate(_db.messages, [
            for (final row in upserts) row._companion(boxId, conversationId),
          ]);
        }
      });
    });
  }

  @override
  Future<void> delete(String conversationId, IsmChatDbBox box) {
    final boxId = _boxId(box);
    return _db.transaction(() async {
      await (_db.delete(_db.messages)..where(
            (t) =>
                t.box.equals(boxId) & t.conversationId.equals(conversationId),
          ))
          .go();
      if (box == IsmChatDbBox.main) {
        await (_db.delete(
          _db.conversations,
        )..where((t) => t.id.equals(conversationId))).go();
      }
    });
  }

  @override
  Future<Map<String, IsmChatMessages>> readPending() async {
    final rows =
        await (_db.select(_db.messages)
              ..where((t) => t.box.equals(_pendingBox))
              ..orderBy([(t) => OrderingTerm.asc(t.rowId)]))
            .get();
    if (rows.isEmpty) return {};
    final decoded = await IsmChatStoreCodec.decodeAll(
      rows.map(_payload).toList(),
    );
    final grouped = <String, Map<String, Object?>>{};
    for (var i = 0; i < rows.length; i++) {
      (grouped[rows[i].conversationId] ??= {})[rows[i].storageKey] = decoded[i];
    }
    final result = <String, IsmChatMessages>{};
    for (final entry in grouped.entries) {
      final messages = entry.value.messageMap;
      if (messages.isNotEmpty) result[entry.key] = messages;
    }
    return result;
  }

  // -------------------------------------------------------------- key-value

  @override
  Future<String?> getValue(String key) async => (await (_db.select(
    _db.keyValues,
  )..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  @override
  Future<List<String?>> getValues(List<String> keys) async {
    if (keys.isEmpty) return const [];
    final found = <String, String>{};
    for (var i = 0; i < keys.length; i += _chunkSize) {
      final chunk = keys.sublist(
        i,
        i + _chunkSize > keys.length ? keys.length : i + _chunkSize,
      );
      for (final row in await (_db.select(
        _db.keyValues,
      )..where((t) => t.key.isIn(chunk))).get()) {
        found[row.key] = row.value;
      }
    }
    return [for (final key in keys) found[key]];
  }

  @override
  Future<List<String>> getKeys() async {
    final rows =
        await (_db.selectOnly(_db.keyValues)
              ..addColumns([_db.keyValues.key])
              ..orderBy([OrderingTerm.asc(_db.keyValues.key)]))
            .get();
    return [for (final row in rows) row.read(_db.keyValues.key)!];
  }

  @override
  Future<void> putValue(String key, String value) => _db
      .into(_db.keyValues)
      .insertOnConflictUpdate(
        KeyValuesCompanion.insert(key: key, value: value),
      );

  @override
  Future<void> deleteValues(Iterable<String> keys) async {
    final list = keys.toList();
    if (list.isEmpty) return;
    await _db.batch((batch) {
      for (var i = 0; i < list.length; i += _chunkSize) {
        final chunk = list.sublist(
          i,
          i + _chunkSize > list.length ? list.length : i + _chunkSize,
        );
        batch.deleteWhere(_db.keyValues, (t) => t.key.isIn(chunk));
      }
    });
  }

  @override
  Future<void> clearValues() => _db.delete(_db.keyValues).go();

  @override
  Future<void> clear() async {
    await _db.transaction(() async {
      await _db.delete(_db.messages).go();
      await _db.delete(_db.conversations).go();
      await _db.delete(_db.keyValues).go();
    });
    // Deleted rows stay readable in free pages and in the log until
    // overwritten. Rebuild the file and empty the log, so the previous
    // account's messages are gone from disk, not just unlisted. Quick on an
    // emptied database.
    try {
      await _db.customStatement('VACUUM');
      await _db.customSelect('PRAGMA wal_checkpoint(TRUNCATE)').get();
    } catch (e, st) {
      // Another engine of the app reading at this moment; the rows are
      // deleted all the same.
      IsmChatLog.error('IsmChat DB: compacting after clear failed: $e', st);
    }
  }

  @override
  Future<void> close() => _db.close();

  // ------------------------------------------------------- store bookkeeping

  /// Value of the store's own bookkeeping entry [key] (kept on logout).
  Future<String?> getMeta(String key) async => (await (_db.select(
    _db.meta,
  )..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  /// Stores the bookkeeping entry [key].
  Future<void> putMeta(String key, String value) => _db
      .into(_db.meta)
      .insertOnConflictUpdate(MetaCompanion.insert(key: key, value: value));

  /// Runs raw SQL, for tests that plant a corrupt row.
  @visibleForTesting
  Future<void> debugExecute(String sql, [List<Object?> args = const []]) =>
      _db.customStatement(sql, args);

  // ------------------------------------------------------------- migration

  /// Adds a conversation and its messages from an older store.
  ///
  /// Rows that already exist are kept: an import never overwrites newer
  /// data, and running it twice changes nothing.
  Future<void> importConversation({
    required String conversationId,
    required String summary,
    required int lastMessageAt,
    required List<IsmChatSqliteMessageRow> messages,
  }) => _db.transaction(() async {
    await _db.batch((batch) {
      batch
        ..insert(
          _db.conversations,
          ConversationsCompanion.insert(
            id: conversationId,
            lastMessageAt: Value(lastMessageAt),
            payload: summary,
          ),
          mode: InsertMode.insertOrIgnore,
        )
        ..insertAll(_db.messages, [
          for (final row in messages) row._companion(_mainBox, conversationId),
        ], mode: InsertMode.insertOrIgnore);
    });
  });

  /// Adds unsent messages from an older store; existing rows are kept.
  Future<void> importPending(
    String conversationId,
    List<IsmChatSqliteMessageRow> messages,
  ) => _db.batch((batch) {
    batch.insertAll(_db.messages, [
      for (final row in messages) row._companion(_pendingBox, conversationId),
    ], mode: InsertMode.insertOrIgnore);
  });

  /// Adds key-value entries from an older store; existing keys are kept.
  Future<void> importValues(Map<String, String> values) => _db.batch((batch) {
    batch.insertAll(_db.keyValues, [
      for (final entry in values.entries)
        KeyValuesCompanion.insert(key: entry.key, value: entry.value),
    ], mode: InsertMode.insertOrIgnore);
  });

  /// Number of stored conversations and of messages in each box.
  Future<({int conversations, int messages, int pending})> counts() async {
    final row = await _db
        .customSelect(
          'SELECT '
          '(SELECT count(*) FROM conversations) AS c, '
          '(SELECT count(*) FROM messages WHERE box = 0) AS m, '
          '(SELECT count(*) FROM messages WHERE box = 1) AS p',
          readsFrom: {_db.conversations, _db.messages},
        )
        .getSingle();
    return (
      conversations: row.read<int>('c'),
      messages: row.read<int>('m'),
      pending: row.read<int>('p'),
    );
  }
}
