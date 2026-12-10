import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/hive_store.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/local_store.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/sqlite_store.dart';
import 'package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart';

/// Moves an install's Hive store (SDK versions before SQLite) to SQLite.
///
/// Runs once, while the SDK initializes and before anything reads the
/// store:
///
/// 1. Unsent messages first: they exist nowhere else.
/// 2. Drafts, the signed-in user and other small values.
/// 3. Conversations one at a time, so memory holds a single chat.
/// 4. Checks that SQLite holds every row read, then marks the move done.
///
/// Rows already in SQLite are kept, so running it again after an
/// interruption (the app killed mid-way) simply finishes the job. If it
/// fails, the SQLite copy is emptied and the session keeps using Hive as
/// before; the next launch tries again. Hive's data is cleared [retention]
/// after a successful move (right away for an encrypted store), or at
/// logout.
///
/// Reports `db_migration_started`, `db_migration_completed` and
/// `db_migration_failed` through `IsmChatConfig.onEvent`.
class IsmChatHiveMigration {
  IsmChatHiveMigration({
    required this.legacy,
    required this.target,
    this.retention = legacyRetention,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Meta key: when the move finished (milliseconds since epoch).
  static const String doneKey = 'hive_migration_done_at';

  /// Meta key: when the Hive copy was cleared.
  static const String legacyClearedKey = 'hive_legacy_cleared_at';

  /// Written into Hive once its data has moved, so a SQLite file that was
  /// lost later is not refilled from this older copy.
  static const String movedMarkerKey = '__ismchat_moved_to_sqlite';

  /// How long Hive's copy is kept after a successful move, for a fix-up
  /// release to read it again if ever needed.
  static const Duration legacyRetention = Duration(days: 14);

  /// How long Hive's copy is kept after the move: [legacyRetention], or
  /// zero to delete it right away (Hive's copy is not encrypted).
  final Duration retention;

  /// The Hive store; null when it could not be opened.
  final IsmChatHiveStore? legacy;

  /// The SQLite store, already open.
  final IsmChatSqliteStore target;

  final DateTime Function() _clock;

  int get _now => _clock().millisecondsSinceEpoch;

  /// Moves the data if needed. Returns the store to use this session:
  /// [target], or [legacy] when the move failed.
  Future<IsmChatLocalStore> run() async {
    final doneAt = await target.getMeta(doneKey);
    if (doneAt != null) {
      await _afterMove(int.tryParse(doneAt));
      return target;
    }
    final legacy = this.legacy;
    // Nothing readable to move now. Not marked done, so a later launch that
    // can open Hive still moves it, without overwriting newer rows.
    if (legacy == null) return target;
    if (await legacy.getValue(movedMarkerKey) != null || await legacy.isEmpty) {
      // A fresh install, or moved before and the SQLite file is new: Hive's
      // copy is older than what the server will send. Start empty.
      await target.putMeta(doneKey, '$_now');
      return target;
    }

    final watch = Stopwatch()..start();
    _emit('db_migration_started');
    try {
      final copied = await _copy(legacy);
      final stored = await target.counts();
      if (stored.conversations < copied.conversations ||
          stored.messages < copied.messages ||
          stored.pending < copied.pending) {
        throw StateError(
          'SQLite holds fewer rows than were copied: $stored vs $copied',
        );
      }
      final doneAt = _now;
      await target.putMeta(doneKey, '$doneAt');
      await legacy.putValue(movedMarkerKey, '$doneAt');
      if (retention == Duration.zero) await _afterMove(doneAt);
      IsmChatLog.success(
        '[MIGRATED] - local chat data moved to SQLite in '
        '${watch.elapsedMilliseconds} ms: $copied',
      );
      _emit(
        'db_migration_completed',
        durationMs: watch.elapsedMilliseconds,
        message: copied.toString(),
      );
      return target;
    } catch (e, st) {
      IsmChatLog.error('IsmChat DB migration failed, keeping Hive: $e', st);
      _emit(
        'db_migration_failed',
        durationMs: watch.elapsedMilliseconds,
        isError: true,
        message: '$e',
        exception: e,
        stackTrace: st,
      );
      // The next attempt starts clean; this session writes to Hive.
      try {
        await target.clear();
      } catch (_) {}
      return legacy;
    }
  }

  Future<_Copied> _copy(IsmChatHiveStore legacy) async {
    var skipped = 0;

    var pending = 0;
    for (final id in await legacy.pendingConversationIds()) {
      final raw = await legacy.rawPending(id);
      if (raw == null || raw.isEmpty) continue;
      final rows = <IsmChatSqliteMessageRow>[];
      for (final entry in raw.entries) {
        final row = _messageRow('${entry.key}', entry.value);
        if (row == null) {
          skipped++;
        } else {
          rows.add(row);
        }
      }
      if (rows.isEmpty) continue;
      await target.importPending(id, rows);
      pending += rows.length;
    }

    final keys = [
      for (final key in await legacy.getKeys())
        if (key != movedMarkerKey) key,
    ];
    final values = await legacy.getValues(keys);
    final entries = <String, String>{
      for (var i = 0; i < keys.length && i < values.length; i++)
        if (values[i] != null) keys[i]: values[i]!,
    };
    if (entries.isNotEmpty) await target.importValues(entries);

    var conversations = 0;
    var messages = 0;
    for (final id in await legacy.conversationIds()) {
      final raw = await legacy.rawConversation(id);
      if (raw == null || raw.isEmpty) continue;
      final split = raw.length < IsmChatStoreCodec.backgroundDecodeThreshold
          ? _split(raw)
          : await compute(_split, raw, debugLabel: 'IsmChat DB migration');
      if (split == null) {
        skipped++;
        IsmChatLog.error('IsmChat DB migration: skipped unreadable chat $id');
        continue;
      }
      skipped += split.skipped;
      await target.importConversation(
        conversationId: id,
        summary: split.summary,
        lastMessageAt: split.lastMessageAt,
        messages: split.rows,
      );
      conversations++;
      messages += split.rows.length;
    }

    return _Copied(
      conversations: conversations,
      messages: messages,
      pending: pending,
      values: entries.length,
      skipped: skipped,
    );
  }

  /// Clears Hive's copy once [retention] has passed.
  Future<void> _afterMove(int? doneAt) async {
    final legacy = this.legacy;
    if (legacy == null || await target.getMeta(legacyClearedKey) != null) {
      return;
    }
    try {
      if (doneAt != null && _now - doneAt >= retention.inMilliseconds) {
        await legacy.clear();
        await target.putMeta(legacyClearedKey, '$_now');
      } else if (await legacy.getValue(movedMarkerKey) == null &&
          !await legacy.isEmpty) {
        // The app stopped between marking SQLite and marking Hive.
        await legacy.putValue(movedMarkerKey, '$_now');
      }
    } catch (e, st) {
      IsmChatLog.error('IsmChat DB: clearing the Hive copy failed: $e', st);
    }
  }

  static void _emit(
    String name, {
    int? durationMs,
    bool isError = false,
    String? message,
    Object? exception,
    StackTrace? stackTrace,
  }) => IsmChatSdkEvents.emit(
    IsmChatSdkEvent(
      source: IsmChatEventSource.internal,
      name: name,
      isError: isError,
      operation: 'hive_to_sqlite',
      durationMs: durationMs,
      errorType: isError ? IsmChatEventErrorType.exception : null,
      message: message,
      exception: exception,
      stackTrace: stackTrace,
    ),
  );
}

/// One conversation document split into rows; null when [raw] is not a
/// conversation. Top-level data only, so it can run in another isolate.
_Split? _split(String raw) {
  final decoded = IsmChatStoreCodec.decodeOrNull(raw);
  if (decoded is! Map<String, dynamic>) return null;
  final messages = decoded.remove('messages');
  final rows = <IsmChatSqliteMessageRow>[];
  var skipped = 0;
  if (messages is Map) {
    for (final entry in messages.entries) {
      final row = _messageRow('${entry.key}', entry.value);
      if (row == null) {
        skipped++;
      } else {
        rows.add(row);
      }
    }
  }
  return _Split(
    summary: jsonEncode(decoded),
    lastMessageAt: _toInt(decoded['lastMessageSentAt']),
    rows: rows,
    skipped: skipped,
  );
}

/// A stored message (JSON text or an already decoded map) as a row; null
/// when it is not a message object.
IsmChatSqliteMessageRow? _messageRow(String storageKey, Object? value) {
  Object? map;
  String payload;
  if (value is String) {
    map = IsmChatStoreCodec.decodeOrNull(value);
    payload = value;
  } else if (value is Map) {
    map = value;
    try {
      payload = jsonEncode(value);
    } catch (_) {
      return null;
    }
  } else {
    return null;
  }
  if (map is! Map) return null;
  final id = map['messageId'];
  final meeting = map['meetingId'];
  return IsmChatSqliteMessageRow(
    storageKey: storageKey,
    payload: payload,
    messageId: id is String ? id : null,
    meetingId: meeting is String ? meeting : null,
    sentAt: _toInt(map['sentAt']),
  );
}

int _toInt(Object? value) => switch (value) {
  final num number => number.toInt(),
  final String text => int.tryParse(text) ?? 0,
  _ => 0,
};

class _Split {
  const _Split({
    required this.summary,
    required this.lastMessageAt,
    required this.rows,
    required this.skipped,
  });

  final String summary;
  final int lastMessageAt;
  final List<IsmChatSqliteMessageRow> rows;
  final int skipped;
}

class _Copied {
  const _Copied({
    required this.conversations,
    required this.messages,
    required this.pending,
    required this.values,
    required this.skipped,
  });

  final int conversations;
  final int messages;
  final int pending;
  final int values;
  final int skipped;

  @override
  String toString() =>
      'conversations=$conversations messages=$messages '
      'pending=$pending values=$values skipped=$skipped';
}
