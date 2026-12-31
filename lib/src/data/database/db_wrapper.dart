// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/hive_migration.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/hive_store.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/local_store.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/db_key_store.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/open_connection.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/sqlite_store.dart';
import 'package:isometrik_chat_flutter/src/utilities/history_sync_tracker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The SDK's local chat store.
///
/// **Storage:**
/// - Android, iOS, macOS, Windows, Linux: SQLite (drift) on a background
///   isolate. Conversations and messages are separate rows, so an incoming
///   message, a receipt or a list sync touches only its own rows.
/// - Web: Hive (IndexedDB), as in earlier versions.
///
/// On Android and iOS the SQLite file is encrypted when the app bundles
/// SQLite3MultipleCiphers (README, "Encrypt the local database"); see
/// [isEncrypted]. The key is random and kept in the Keychain or Keystore.
///
/// An install that used the Hive store of earlier versions is moved to
/// SQLite once, the first time [create] runs (see `IsmChatHiveMigration`).
///
/// **Writes:** go through [updateConversation], which orders the writers of
/// each conversation. Give it a [IsmChatMessageScope] that loads only the
/// messages the change reads.
///
/// **Usage:**
/// ```dart
/// final db = await IsmChatDBWrapper.create('chat_db');
/// await db.saveConversation(conversation: conversation);
/// final conversations = await db.getConversationSummaries();
/// ```
///
/// **See Also:**
/// - [MODULE_DATA.md] - Data module documentation
/// - [ARCHITECTURE.md] - Architecture documentation
class IsmChatDBWrapper {
  IsmChatDBWrapper._(
    this._store, {
    IsmChatHiveStore? legacy,
    this.isEncrypted = false,
  }) : _legacy = legacy,
       userDetailsBox = IsmChatKeyValueBox._(_store);

  /// A wrapper over [store], for tests.
  @visibleForTesting
  factory IsmChatDBWrapper.withStore(IsmChatLocalStore store) =>
      IsmChatDBWrapper._(store);

  final IsmChatLocalStore _store;

  /// The Hive store of earlier versions, kept to clear its copy at logout.
  /// Null on web (where it is [_store]) and when it could not be opened.
  final IsmChatHiveStore? _legacy;

  /// Small values: drafts, keyboard heights, the signed-in user and the
  /// like. Same methods as the Hive box it replaces.
  final IsmChatKeyValueBox userDetailsBox;

  /// The store behind this wrapper, for tests.
  @visibleForTesting
  IsmChatLocalStore get debugStore => _store;

  /// The engine in use: `sqlite`, or `hive` on web (and for a session whose
  /// move to SQLite failed; it is retried at the next launch).
  String get storeName => _store.name;

  /// Whether the database file is encrypted on disk.
  ///
  /// True on Android and iOS when the app bundles SQLite3MultipleCiphers
  /// (README, "Encrypt the local database"). Web and desktop are not
  /// encrypted.
  final bool isEncrypted;

  /// Overrides the platform check of [create] (Android and iOS only), so
  /// tests on a desktop host can encrypt.
  @visibleForTesting
  static bool? debugEncryptOnThisPlatform;

  /// Logged once per process when encryption is available but not set up.
  static bool _toldNotEncrypted = false;

  /// In-flight read-modify-save chains, one per conversation and box.
  ///
  /// MQTT message insert, delivery, and read all edit the same conversation.
  /// A handler that read it before another save finishes would write that
  /// stale copy back and drop the newer message. Callers that change
  /// messages should use [updateConversation] instead of get-then-save.
  final Map<String, Future<void>> _conversationWriteQueues = {};

  /// Bumped by [clearChatLocalDb]. A queued [updateConversation] that started
  /// before the clear drops its write, so the previous account's rows cannot
  /// reappear after logout.
  int _sessionEpoch = 0;

  /// Opens the local store.
  ///
  /// Call during SDK initialization. On first run after an upgrade from a
  /// Hive-based version it also moves the existing data to SQLite; if that
  /// fails, this session keeps using Hive and the next launch retries.
  ///
  /// **Parameters:**
  /// - `databaseName`: defaults to [IsmChatConfig.dbName]. Names the SQLite
  ///   file (`<name>.sqlite` in the app support directory) and the Hive
  ///   store it replaces.
  /// - `directoryPath`: for tests; replaces the platform directories, which
  ///   `flutter test` does not provide.
  ///
  /// **Throws** when no store can be opened (for example, iOS before the
  /// first unlock); the SDK then runs without a local cache.
  static Future<IsmChatDBWrapper> create([
    String? databaseName,
    String? directoryPath,
  ]) async {
    final dbName = databaseName ?? IsmChatConfig.dbName;
    if (kIsWeb || !ismChatSqliteSupported) {
      return IsmChatDBWrapper._(await IsmChatHiveStore.open(dbName));
    }

    // Opened first, at the same point and path as before (see
    // IsmChatHiveStore.open): it is also the source of the move.
    final documents =
        directoryPath ?? (await getApplicationDocumentsDirectory()).path;
    IsmChatHiveStore? legacy;
    try {
      legacy = await IsmChatHiveStore.open(dbName, path: '$documents/$dbName');
    } catch (e, st) {
      IsmChatLog.error('IsmChat DB: Hive store unavailable: $e', st);
    }

    final IsmChatSqliteStore sqlite;
    String? key;
    try {
      final support =
          directoryPath ?? (await getApplicationSupportDirectory()).path;
      final fileName = _fileNameFor(dbName);
      key = await _databaseKey(fileName);
      sqlite = await IsmChatSqliteStore.open(
        p.join(support, '$fileName.sqlite'),
        key: key,
      );
    } catch (e, st) {
      // Until its data has moved, Hive still holds everything: keep using it.
      if (legacy != null &&
          await legacy.getValue(IsmChatHiveMigration.movedMarkerKey) == null) {
        IsmChatLog.error('IsmChat DB: SQLite unavailable, using Hive: $e', st);
        return IsmChatDBWrapper._(legacy);
      }
      rethrow;
    }

    final store = await IsmChatHiveMigration(
      legacy: legacy,
      target: sqlite,
      // Hive's copy is not encrypted: with an encrypted store it is deleted
      // right after the move instead of being kept as a fallback.
      retention: key != null
          ? Duration.zero
          : IsmChatHiveMigration.legacyRetention,
    ).run();
    if (!identical(store, sqlite)) {
      await sqlite.close();
      return IsmChatDBWrapper._(store);
    }
    IsmChatLog.success(
      '[OPENED] - IsmChat database (SQLite'
      '${key != null ? ', encrypted' : ''})',
    );
    return IsmChatDBWrapper._(sqlite, legacy: legacy, isEncrypted: key != null);
  }

  /// The key to encrypt the database file [fileName] with, or null to keep
  /// it plain: on web and desktop, and when the app does not bundle
  /// SQLite3MultipleCiphers.
  ///
  /// Throws when the key cannot be read from secure storage; the file is
  /// then left alone.
  static Future<String?> _databaseKey(String fileName) async {
    if (!(debugEncryptOnThisPlatform ?? ismChatSqliteEncryptsHere)) {
      return null;
    }
    if (!ismChatSqliteCanEncrypt()) {
      if (!_toldNotEncrypted) {
        _toldNotEncrypted = true;
        IsmChatLog.info(
          'IsmChat DB: stored unencrypted. To encrypt it, add sqlite3mc to '
          'your pubspec.yaml (README, "Encrypt the local database").',
        );
      }
      return null;
    }
    return IsmChatDbKeyStore.instance.keyFor(fileName);
  }

  /// [dbName] as a file name.
  static String _fileNameFor(String dbName) {
    final safe = dbName.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return safe.isEmpty ? IsmChatStrings.dbname : safe;
  }

  bool _closed = false;

  /// Whether [close] was called, for tests.
  @visibleForTesting
  bool get isClosed => _closed;

  /// Closes the store. The wrapper cannot be used afterwards. Calling it
  /// again does nothing.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _store.close();
    if (!identical(_legacy, _store)) await _legacy?.close();
  }

  Map<String, List<IsmChatMessageModel>> pendingMessages = {};

  Map<String, List<IsmChatMessageModel>> forwardMessages = {};

  /// Disconnects MQTT, then deletes every local chat entry (logout).
  Future<void> deleteChatLocalDb() async {
    if (IsmChatConfig.shouldSetupMqtt &&
        Get.isRegistered<IsmChatMqttController>()) {
      final mqttController = Get.find<IsmChatMqttController>();
      // Unconditionally: the connected flag is debounced, and a client that
      // is mid auto-reconnect would otherwise keep running. Both calls are
      // safe when the client is already down.
      mqttController.mqttHelper.unsubscribeTopics(
        mqttController.subscribedTopics,
      );
      mqttController.mqttHelper.disconnect();
    }
    await clearChatLocalDb();
  }

  /// Deletes every local chat entry: conversations, messages, unsent
  /// messages, drafts and other values.
  Future<void> clearChatLocalDb() async {
    _sessionEpoch++;
    IsmChatHistorySyncTracker.reset();
    await _store.clear();
    final legacy = _legacy;
    if (legacy != null && !identical(legacy, _store)) {
      // The Hive copy kept after the move must not outlive the account.
      try {
        await legacy.clear();
      } catch (e, st) {
        IsmChatLog.error('IsmChat DB: clearing the Hive copy failed: $e', st);
      }
    }
    IsmChatLog.success('[CLEARED] - All entries are removed from database');
  }

  String _draftKey(String conversationId) =>
      '${IsmChatStrings.draftKeyPrefix}$conversationId';

  /// Storage key of the thread composer draft for one thread.
  static String threadDraftKey(String conversationId, String threadRootId) =>
      '${IsmChatStrings.threadDraftKeyPrefix}${conversationId}_$threadRootId';

  /// Composer draft saved for [conversationId], if any.
  ///
  /// Stored in the key-value box ([userDetailsBox]): on web, Hive's IndexedDB
  /// schema is fixed at version 1, so no new box can be added there.
  Future<IsmChatDraftModel?> getDraft(String conversationId) =>
      conversationId.isEmpty
      ? Future.value()
      : getDraftByKey(_draftKey(conversationId));

  /// Saves [draft] for [conversationId]. A null or empty draft deletes it.
  Future<void> saveDraft(
    String conversationId,
    IsmChatDraftModel? draft,
  ) async {
    if (conversationId.isEmpty) return;
    await saveDraftByKey(_draftKey(conversationId), draft);
  }

  /// Draft stored under [key] ([threadDraftKey] or a channel draft key).
  Future<IsmChatDraftModel?> getDraftByKey(String key) async {
    try {
      final raw = await userDetailsBox.get(key);
      if (raw == null || raw.isEmpty) return null;
      final draft = IsmChatDraftModel.fromJson(raw);
      return draft.isEmpty ? null : draft;
    } catch (e, st) {
      IsmChatLog.error('IsmChat getDraft error :- $e', st);
      return null;
    }
  }

  /// Saves [draft] under [key]. A null or empty draft deletes it.
  Future<void> saveDraftByKey(String key, IsmChatDraftModel? draft) async {
    try {
      if (draft == null || draft.isEmpty) {
        await userDetailsBox.delete(key);
      } else {
        await userDetailsBox.put(key, draft.toJson());
      }
    } catch (e, st) {
      IsmChatLog.error('IsmChat saveDraft error :- $e', st);
    }
  }

  /// All saved channel composer drafts, keyed by conversation id.
  ///
  /// Thread drafts are not included.
  Future<Map<String, IsmChatDraftModel>> getAllDrafts() async {
    final drafts = <String, IsmChatDraftModel>{};
    try {
      final keys = (await userDetailsBox.getAllKeys())
          .where((key) => key.startsWith(IsmChatStrings.draftKeyPrefix))
          .toList();
      if (keys.isEmpty) return drafts;
      final values = await userDetailsBox.getAll(keys);
      for (var i = 0; i < keys.length; i++) {
        final raw = values[i];
        if (raw == null || raw.isEmpty) continue;
        try {
          final draft = IsmChatDraftModel.fromJson(raw);
          if (draft.isEmpty) continue;
          drafts[keys[i].substring(IsmChatStrings.draftKeyPrefix.length)] =
              draft;
        } catch (_) {}
      }
    } catch (e, st) {
      IsmChatLog.error('IsmChat getAllDrafts error :- $e', st);
    }
    return drafts;
  }

  /// Deletes the channel draft and every thread draft of [conversationId].
  Future<void> removeDraftsOfConversation(String conversationId) async {
    if (conversationId.isEmpty) return;
    try {
      final threadPrefix =
          '${IsmChatStrings.threadDraftKeyPrefix}${conversationId}_';
      final keys = (await userDetailsBox.getAllKeys())
          .where(
            (key) =>
                key == _draftKey(conversationId) ||
                key.startsWith(threadPrefix),
          )
          .toList();
      if (keys.isNotEmpty) await userDetailsBox.deleteAll(keys);
    } catch (e, st) {
      IsmChatLog.error('IsmChat removeDrafts error :- $e', st);
    }
  }

  /// Soft-keyboard height saved for [orientation] (`portrait` / `landscape`).
  ///
  /// In the key-value box, like drafts (see [getDraft]).
  Future<double?> getKeyboardHeight(String orientation) async {
    try {
      final raw = await userDetailsBox.get(
        '${IsmChatStrings.keyboardHeightKeyPrefix}$orientation',
      );
      return raw == null ? null : double.tryParse(raw);
    } catch (e, st) {
      IsmChatLog.error('IsmChat getKeyboardHeight error :- $e', st);
      return null;
    }
  }

  /// Saves the soft-keyboard [height] for [orientation].
  Future<void> saveKeyboardHeight(String orientation, double height) async {
    try {
      await userDetailsBox.put(
        '${IsmChatStrings.keyboardHeightKeyPrefix}$orientation',
        height.toString(),
      );
    } catch (e, st) {
      IsmChatLog.error('IsmChat saveKeyboardHeight error :- $e', st);
    }
  }

  /// User-box key prefix of a conversation's synced-through watermark.
  static const String _syncedThroughKeyPrefix = 'syncedThrough_';

  /// Message time up to which [conversationId]'s stored history is known to
  /// match the server (see [IsmChatHistorySyncTracker]), if any.
  ///
  /// In the user box for the same reason as drafts (see [getDraft]).
  Future<int?> getSyncedThrough(String conversationId) async {
    if (conversationId.isEmpty) return null;
    try {
      final raw =
          await userDetailsBox.get('$_syncedThroughKeyPrefix$conversationId');
      return raw == null ? null : int.tryParse(raw);
    } catch (e, st) {
      IsmChatLog.error('IsmChat getSyncedThrough error :- $e', st);
      return null;
    }
  }

  /// Saves [conversationId]'s synced-through [watermark].
  Future<void> saveSyncedThrough(String conversationId, int watermark) async {
    if (conversationId.isEmpty) return;
    try {
      await userDetailsBox.put(
        '$_syncedThroughKeyPrefix$conversationId',
        watermark.toString(),
      );
    } catch (e, st) {
      IsmChatLog.error('IsmChat saveSyncedThrough error :- $e', st);
    }
  }

  ///  clear all messages for perticular user
  Future<void> clearAllMessage({required String conversationId}) async {
    await updateConversation(
      conversationId: conversationId,
      update: (conversation) => conversation?.withClearedMessageHistory(),
    );
    if (IsmChatUtility.chatPageControllerRegistered) {
      await IsmChatUtility.chatPageController.getMessagesFromDB(conversationId);
    }
  }

  /// Every stored conversation with all its cached messages.
  ///
  /// Decodes every message of every chat: use [getConversationSummaries]
  /// when the messages are not needed.
  Future<List<IsmChatConversationModel>> getAllConversations() =>
      _store.readAll();

  /// Every stored conversation without its message history.
  ///
  /// Each holds at most the message its list preview points at (by
  /// `lastMessageDetails.messageId`), which is enough to check the preview.
  /// On web (Hive) the conversations come with all their messages.
  Future<List<IsmChatConversationModel>> getConversationSummaries() =>
      _store.readSummaries();

  /// Pending (unsent) messages of every conversation, keyed by each row's
  /// `sentAt` key as before.
  ///
  /// When two conversations hold a row under the same key, the later one is
  /// keyed `conversationId:sentAt` so neither is lost. Use
  /// [getAllPendingMessagesByConversation] when grouping matters.
  Future<IsmChatMessages> getAllPendingMessages() async {
    final all = <String, IsmChatMessageModel>{};
    for (final messages
        in (await getAllPendingMessagesByConversation()).values) {
      for (final entry in messages.entries) {
        final key = all.containsKey(entry.key)
            ? '${entry.value.conversationId ?? ''}:${entry.key}'
            : entry.key;
        all[key] = entry.value;
      }
    }
    return all;
  }

  /// Pending (unsent) messages grouped by conversation id.
  ///
  /// The previous single-map form returned only the first conversation, so
  /// the offline queue of every other chat never flushed on reconnect.
  Future<Map<String, IsmChatMessages>> getAllPendingMessagesByConversation() =>
      _store.readPending();

  /// Whether [conversationId] is stored in the main box.
  ///
  /// Reads no message, so it is cheap enough to call on the send path before
  /// the bubble is shown.
  Future<bool> hasConversation(String conversationId) async {
    if (conversationId.isEmpty) return false;
    return _store.hasConversation(conversationId);
  }

  /// One stored conversation with the messages in [scope] (all by default).
  ///
  /// For [IsmChatDbBox.pending] the result holds only the unsent messages,
  /// and is null when there are none.
  Future<IsmChatConversationModel?> getConversation(
    String conversationId, {
    IsmChatDbBox dbBox = IsmChatDbBox.main,
    IsmChatMessageScope scope = IsmChatMessageScope.all,
  }) async {
    if (conversationId.isEmpty) return null;
    return (await _store.read(
      conversationId,
      box: dbBox,
      scope: scope,
    )).conversation;
  }

  /// Replaces the stored conversation, messages included.
  ///
  /// Not ordered with other writers: to change a stored conversation, use
  /// [updateConversation].
  Future<bool> saveConversation({
    required IsmChatConversationModel conversation,
    IsmChatDbBox dbBox = IsmChatDbBox.main,
  }) async {
    final id = conversation.conversationId?.trim() ?? '';
    if (id.isEmpty) return false;
    try {
      await _store.write(
        conversation.conversationId!,
        conversation,
        box: dbBox,
      );
      return true;
    } catch (e, st) {
      IsmChatLog.error('$e $st');
      return false;
    }
  }

  /// Reads, edits, and saves one conversation without overlapping writers.
  ///
  /// [update] receives the conversation loaded inside the queue (`null` when
  /// nothing is stored yet). Return the conversation to persist, or `null` to
  /// leave storage unchanged. Returns the saved conversation, or `null` when
  /// nothing was written.
  ///
  /// [scope] picks the messages loaded for [update]; only changes among them
  /// are saved, and messages it did not load are never deleted. The default
  /// loads the whole history: pass a narrower scope (such as
  /// [IsmChatMessageScope.forMessage] or [IsmChatMessageScope.none]) when
  /// [update] reads only a few messages.
  ///
  /// Reuse this for MQTT message insert, delivery, read, and status sync.
  /// A direct [getConversation] followed by [saveConversation] can overwrite a
  /// message that was inserted after the read started.
  Future<IsmChatConversationModel?> updateConversation({
    required String conversationId,
    required FutureOr<IsmChatConversationModel?> Function(
      IsmChatConversationModel? current,
    )
    update,
    IsmChatDbBox dbBox = IsmChatDbBox.main,
    IsmChatMessageScope scope = IsmChatMessageScope.all,
  }) async {
    final id = conversationId.trim();
    if (id.isEmpty) return null;

    final epoch = _sessionEpoch;
    return _inConversationQueue(id, dbBox, () async {
      if (epoch != _sessionEpoch) return null;
      final stored = await _store.read(
        id,
        box: dbBox,
        scope: scope,
        forUpdate: true,
      );
      final next = await update(stored.conversation);
      if (next == null || epoch != _sessionEpoch) return null;
      try {
        await _store.write(id, next, box: dbBox, previous: stored);
      } catch (e, st) {
        IsmChatLog.error('IsmChat DB: saving $id failed: $e', st);
        return null;
      }
      _noteOpenChatMessagesSaved(id);
      return next;
    });
  }

  /// Runs [task] after every earlier writer of the same stored conversation
  /// has finished, and before any later one starts.
  ///
  /// Must not be awaited from inside another task of the same conversation:
  /// it would wait for itself.
  Future<T> _inConversationQueue<T>(
    String conversationId,
    IsmChatDbBox dbBox,
    Future<T> Function() task,
  ) async {
    final queueKey = '${dbBox.name}:${conversationId.trim()}';
    final previous = _conversationWriteQueues[queueKey] ?? Future<void>.value();
    final gate = Completer<void>();
    _conversationWriteQueues[queueKey] = gate.future;

    // A failed earlier writer must not block every later message.
    await previous.catchError((Object _) {});
    try {
      return await task();
    } finally {
      if (!gate.isCompleted) {
        gate.complete();
      }
      if (identical(_conversationWriteQueues[queueKey], gate.future)) {
        // remove() returns the queued Future. Drop the entry synchronously;
        // awaiting here would let the next writer replace the map entry first.
        unawaited(
          _conversationWriteQueues.remove(queueKey) ?? Future<void>.value(),
        );
      }
    }
  }

  /// Tells the open chat that its stored message map just changed.
  ///
  /// The chat page records a generation before reading the store and skips
  /// that snapshot when a newer save landed during the read.
  void _noteOpenChatMessagesSaved(String conversationId) {
    if (!IsmChatUtility.chatPageControllerRegistered) return;
    final controller = IsmChatUtility.chatPageController;
    if ((controller.conversation?.conversationId ?? '') != conversationId) {
      return;
    }
    controller.bumpMessagesGeneration();
  }

  /// Removes persisted block/unblock banner messages and refreshes last message.
  ///
  /// Why this exists:
  /// - The centered "You blocked this user" banner is rendered from message rows
  ///   whose `customType` is `block` / `unblock`.
  /// - On unblock we must remove these rows from local DB, otherwise they can
  ///   re-hydrate when `getMessagesFromDB()` reads from Hive.
  /// - Additionally, conversation list's last message preview can remain stuck
  ///   on the banner unless we recompute `lastMessageDetails`.
  ///
  /// This helper is intentionally in the DB layer so it can be reused from:
  /// - chat page unblock flow
  /// - MQTT unblock events
  /// - unblock-from-settings flows
  Future<void> purgeBlockUnblockAndRefreshLastMessage(
    String conversationId,
  ) async {
    if (conversationId.trim().isEmpty) return;
    await updateConversation(
      conversationId: conversationId,
      update: (existing) => existing == null
          ? null
          : _purgeBlockUnblockRows(existing, conversationId),
    );
  }

  IsmChatConversationModel? _purgeBlockUnblockRows(
    IsmChatConversationModel existing,
    String conversationId,
  ) {
    final existingMessages = existing.messages;
    if (existingMessages == null || existingMessages.isEmpty) return null;

    // 1) Remove block/unblock banner rows.
    final cleaned = Map<String, IsmChatMessageModel>.from(existingMessages);
    cleaned.removeWhere(
      (_, msg) =>
          msg.customType == IsmChatCustomMessageType.block ||
          msg.customType == IsmChatCustomMessageType.unblock,
    );

    // 2) Recompute last message (exclude conversationCreated/date, and banners).
    final remaining = cleaned.values.toList()
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
    IsmChatMessageModel? last;
    for (var i = remaining.length - 1; i >= 0; i--) {
      final m = remaining[i];
      if (m.customType == IsmChatCustomMessageType.conversationCreated ||
          m.customType == IsmChatCustomMessageType.date ||
          m.customType == IsmChatCustomMessageType.block ||
          m.customType == IsmChatCustomMessageType.unblock) {
        continue;
      }
      last = m;
      break;
    }

    LastMessageDetails? lastDetails;
    int? lastSentAt;
    if (last != null) {
      lastSentAt = last.sentAt;
      final base = existing.lastMessageDetails;
      if (base != null) {
        lastDetails = base.copyWith(
          sentByMe: last.sentByMe,
          senderId: last.senderInfo?.userId ?? last.initiatorId ?? '',
          senderName:
              last.senderInfo?.userName ??
              last.userName ??
              last.initiatorName ??
              '',
          showInConversation: true,
          sentAt: last.sentAt,
          messageType: last.messageType?.value ?? 0,
          messageId: last.messageId ?? '',
          conversationId: last.conversationId ?? conversationId,
          body: IsmChatUtility.lastMessageBodyForConversationSync(last),
          mentionedUsers: last.mentionedUsers ?? const [],
          customType: last.customType,
          action: last.action,
          deliverCount: last.deliveredTo?.length ?? 0,
          deliveredTo: last.deliveredTo ?? const <MessageStatus>[],
          readCount: last.readBy?.length ?? 0,
          readBy: last.readBy ?? const <MessageStatus>[],
          initiatorId: last.initiatorId,
          members:
              last.members?.map((e) => e.memberName ?? '').toList() ??
              const <String>[],
          metaData: last.metaData,
          audioOnly: last.audioOnly,
          callDurations: last.callDurations,
          meetingId: last.meetingId,
          meetingType: last.meetingType,
          isInvalidMessage: last.isInvalidMessage,
        );
      } else {
        lastDetails = LastMessageDetails(
          showInConversation: true,
          sentAt: last.sentAt,
          senderName:
              last.senderInfo?.userName ??
              last.userName ??
              last.initiatorName ??
              '',
          senderId: last.senderInfo?.userId ?? last.initiatorId ?? '',
          messageType: last.messageType?.value ?? 0,
          messageId: last.messageId ?? '',
          conversationId: last.conversationId ?? conversationId,
          body: IsmChatUtility.lastMessageBodyForConversationSync(last),
          mentionedUsers: last.mentionedUsers ?? const [],
          deliverCount: last.deliveredTo?.length ?? 0,
          readCount: last.readBy?.length ?? 0,
          sentByMe: last.sentByMe,
          customType: last.customType,
          members:
              last.members?.map((e) => e.memberName ?? '').toList() ??
              const <String>[],
          action: last.action,
          userId: last.userId,
          initiatorId: last.initiatorId,
          deliveredTo: last.deliveredTo ?? const <MessageStatus>[],
          readBy: last.readBy ?? const <MessageStatus>[],
          metaData: last.metaData,
          audioOnly: last.audioOnly,
          callDurations: last.callDurations,
          meetingId: last.meetingId,
          meetingType: last.meetingType,
          isInvalidMessage: last.isInvalidMessage,
        );
      }
    }

    return existing.copyWith(
      messages: cleaned,
      lastMessageDetails: lastDetails ?? existing.lastMessageDetails,
      lastMessageSentAt: lastSentAt ?? existing.lastMessageSentAt,
    );
  }

  Future<IsmChatMessages?> getMessage(
    String conversationId, [
    IsmChatDbBox dbBox = IsmChatDbBox.main,
  ]) async {
    if (conversationId.isEmpty) return null;
    return (await getConversation(conversationId, dbBox: dbBox))?.messages;
  }

  /// Map key to store [message] under in [messages] without replacing a
  /// different message.
  ///
  /// Rows are keyed by the sender's send time in milliseconds
  /// (`IsmChatMessageModel.key`). Two messages sent in the same millisecond,
  /// such as two people posting in a busy group, shared that key, and the
  /// later write silently replaced the earlier row in the local copy (and the
  /// chat never fetched it again). Such a message now gets
  /// `'<time>:<messageId>'`. The same message still replaces its own row:
  /// same id, or this device's pending copy that has no id yet.
  static String storageKeyFor(
    Map<String, IsmChatMessageModel> messages,
    IsmChatMessageModel message,
  ) {
    final key = message.key;
    final id = message.messageId?.trim() ?? '';
    if (id.isEmpty) return key;
    final suffixed = '$key:$id';
    if (messages.containsKey(suffixed)) return suffixed;
    final current = messages[key];
    if (current == null) return key;
    final currentId = current.messageId?.trim() ?? '';
    if (currentId == id) return key;
    if (currentId.isEmpty && current.sentByMe == message.sentByMe) return key;
    return suffixed;
  }

  /// One canonical call row per [meetingId]; keeps earliest [sentAt] as map key.
  static Map<String, IsmChatMessageModel> mergeCallMessageIntoMap(
    Map<String, IsmChatMessageModel> messages,
    IsmChatMessageModel incoming,
  ) {
    if (!incoming.isSdkCallBubbleMessage || incoming.meetingId.isNullOrEmpty) {
      // One row per server messageId. A copy stored under another key (local
      // sentAt vs. server sentAt when `messageSentAt` was missing) would
      // otherwise show the same message twice.
      final incomingId = (incoming.messageId ?? '').trim();
      final storageKey = storageKeyFor(messages, incoming);
      if (incomingId.isNotEmpty) {
        messages.removeWhere(
          (key, value) =>
              key != storageKey && (value.messageId ?? '').trim() == incomingId,
        );
      }
      messages[storageKey] = incoming;
      return messages;
    }

    IsmChatMessageModel? existing;
    for (final entry in messages.entries) {
      if (entry.value.meetingId == incoming.meetingId &&
          entry.value.isSdkCallBubbleMessage) {
        existing = entry.value;
        break;
      }
    }

    if (existing == null) {
      messages[storageKeyFor(messages, incoming)] = incoming;
      return messages;
    }

    final anchorSentAt = existing.sentAt;
    final incomingDurations =
        incoming.callDurations
            ?.where((d) => (d.durationInMilliseconds ?? 0) > 0)
            .toList() ??
        const <CallDuration>[];
    var merged = incoming.copyWith(
      sentAt: anchorSentAt,
      meetingType: existing.meetingType ?? incoming.meetingType,
      customType: incoming.isSdkCallBubbleMessage
          ? incoming.customType
          : (existing.customType ?? incoming.customType),
      messageId: _firstNonEmpty(incoming.messageId, existing.messageId),
      conversationId: _firstNonEmpty(
        incoming.conversationId,
        existing.conversationId,
      ),
      senderInfo: incoming.senderInfo ?? existing.senderInfo,
      initiatorId: _firstNonEmpty(incoming.initiatorId, existing.initiatorId),
      callDurations: incomingDurations.isNotEmpty
          ? incoming.callDurations
          : existing.callDurations,
    );
    merged = merged.copyWith(
      sentByMe: IsmChatMessageModel.resolveSentByMe(merged),
    );

    messages.removeWhere(
      (_, value) =>
          value.meetingId == incoming.meetingId && value.isSdkCallBubbleMessage,
    );
    messages[merged.key] = merged;
    return messages;
  }

  /// Upserts a call bubble so each [meetingId] has a single persisted row.
  Future<void> upsertCallMessage(
    IsmChatMessageModel message, [
    IsmChatDbBox dbBox = IsmChatDbBox.main,
  ]) async {
    final conversationId = message.conversationId ?? '';
    if (conversationId.isEmpty) return;

    await updateConversation(
      conversationId: conversationId,
      dbBox: dbBox,
      // The rows mergeCallMessageIntoMap reads: this call's other bubbles and
      // the message's own keys.
      scope: IsmChatMessageScope.forMessage(message),
      update: (conversation) {
        if (conversation == null) return null;
        final mergedMessages = mergeCallMessageIntoMap(
          Map<String, IsmChatMessageModel>.from(conversation.messages ?? {}),
          message,
        );
        // Keep conversation preview in sync (e.g.
        // meetingEndedDueToNoUserPublishing must not stay on "In call" /
        // meetingCreated). Match even when last.meetingId was never stored on
        // LastMessageDetails.
        var last = conversation.lastMessageDetails;
        final incomingMeetingId = message.meetingId?.trim() ?? '';
        final lastMeetingId = last?.meetingId?.trim() ?? '';
        final lastIsSameCall =
            last != null &&
            incomingMeetingId.isNotEmpty &&
            (lastMeetingId == incomingMeetingId ||
                (lastMeetingId.isEmpty && _isCallCustomType(last.customType)));
        if (last != null &&
            lastIsSameCall &&
            (message.action ?? '').isNotEmpty) {
          last = last.copyWith(
            action: message.action,
            meetingId: incomingMeetingId,
            callDurations: (message.callDurations?.isNotEmpty ?? false)
                ? message.callDurations
                : last.callDurations,
            metaData: message.metaData ?? last.metaData,
          );
        }
        return conversation.copyWith(
          messages: mergedMessages,
          lastMessageDetails: last,
        );
      },
    );
  }

  Future<void> saveMessage(
    IsmChatMessageModel message, [
    IsmChatDbBox dbBox = IsmChatDbBox.main,
  ]) async {
    if ((message.messageId == null && message.conversationId == null) ||
        (message.messageId?.trim().isEmpty == true &&
            message.conversationId?.trim().isEmpty == true)) {
      return;
    }

    // Queued so it cannot interleave with a send confirmation or MQTT
    // receipt editing the same conversation (a lost write there either hid
    // a row or resurrected one already moved out of pending).
    await updateConversation(
      conversationId: message.conversationId ?? '',
      dbBox: dbBox,
      // Only the rows storageKeyFor compares against, not the whole chat.
      scope: IsmChatMessageScope.forMessage(message),
      update: (latest) {
        if (latest == null) {
          if (dbBox == IsmChatDbBox.main) return null;
          return IsmChatConversationModel(
            conversationId: message.conversationId,
            messages: {message.key: message},
          );
        }
        final messages = Map<String, IsmChatMessageModel>.from(
          latest.messages ?? const {},
        );
        messages[storageKeyFor(messages, message)] = message;
        return latest.copyWith(messages: messages);
      },
    );
  }

  /// Create Db with user
  ///
  /// Set [syncPinState] only for rows from `GET /chat/conversations`: other
  /// callers do not know the current pin, so an existing row keeps its own.
  Future<void> createAndUpdateConversation(
    IsmChatConversationModel conversationModel, {
    bool syncPinState = false,
  }) async {
    try {
      // Through the write queue: list sync runs during reconnect bursts, and
      // a plain read-then-save here overwrote messages MQTT inserted between
      // the two. Only the conversation's details are read and written: list
      // sync runs once per chat and never changes stored messages.
      await updateConversation(
        conversationId: conversationModel.conversationId ?? '',
        scope: IsmChatMessageScope.none,
        update: (conversation) {
          if (conversation == null) return conversationModel;
          final incomingLast = conversationModel.lastMessageDetails;
          final localLast = conversation.lastMessageDetails;
          var mergedLast = incomingLast;
          if (incomingLast != null &&
              localLast != null &&
              incomingLast.sentAt == localLast.sentAt &&
              incomingLast.senderName.trim().isEmpty &&
              localLast.senderName.trim().isNotEmpty &&
              IsmChatMessageModel.isGroupSystemActorCustomType(
                incomingLast.customType,
              )) {
            mergedLast = incomingLast.copyWith(
              senderName: localLast.senderName,
              senderId: localLast.senderId.isNotEmpty
                  ? localLast.senderId
                  : incomingLast.senderId,
              initiatorId: localLast.initiatorId ?? incomingLast.initiatorId,
              sentByMe: localLast.sentByMe,
            );
          }
          return conversation.copyWith(
            conversationImageUrl: conversationModel.conversationImageUrl,
            conversationTitle: conversationModel.conversationTitle,
            isGroup: conversationModel.isGroup,
            membersCount: conversationModel.membersCount,
            lastMessageDetails: mergedLast,
            messagingDisabled: conversationModel.messagingDisabled,
            unreadMessagesCount: conversationModel.unreadMessagesCount,
            opponentDetails: conversationModel.opponentDetails,
            lastMessageSentAt: conversationModel.lastMessageSentAt,
            config: conversationModel.config,
            metaData: conversationModel.metaData,
            customType: conversationModel.customType,
            members: conversationModel.members,
            leftMembers: conversationModel.leftMembers,
            usersOwnDetails: conversationModel.usersOwnDetails,
            isPinned: syncPinState ? conversationModel.isPinned : null,
            pinnedAt: syncPinState ? conversationModel.pinnedAt : null,
          );
        },
      );
    } catch (e, st) {
      IsmChatLog.error('$e \n$st');
    }
  }

  Future<void> removePendingMessage(
    String conversationId,
    IsmChatMessages messages, [
    IsmChatDbBox dbBox = IsmChatDbBox.pending,
  ]) async {
    if (messages.isEmpty) return;
    final keys = messages.keys.toSet();
    final sentAts = {for (final message in messages.values) message.sentAt};
    await updateConversation(
      conversationId: conversationId,
      dbBox: dbBox,
      update: (current) {
        if (current == null) return null;
        final remaining =
            Map<String, IsmChatMessageModel>.from(current.messages ?? const {})
              ..removeWhere(
                (key, value) =>
                    keys.contains(key) || sentAts.contains(value.sentAt),
              );
        // copyWith keeps title, members and preview; the main box used to be
        // overwritten with a bare model holding only messages.
        return current.copyWith(messages: remaining);
      },
    );
  }

  /// Deletes one stored conversation, or its row of pending messages.
  ///
  /// Runs in the [updateConversation] queue of that conversation: a writer
  /// that had already read it (an incoming message, a receipt) saved it back
  /// right after the delete.
  Future<void> removeConversation(
    String conversationId, [
    IsmChatDbBox dbBox = IsmChatDbBox.main,
  ]) async {
    if (conversationId.trim().isNotEmpty) {
      await _inConversationQueue(
        conversationId,
        dbBox,
        () => _store.delete(conversationId, dbBox),
      );
    }
    if (dbBox == IsmChatDbBox.main) {
      await removeDraftsOfConversation(conversationId);
      try {
        await userDetailsBox.delete('$_syncedThroughKeyPrefix$conversationId');
      } catch (e, st) {
        IsmChatLog.error('IsmChat remove syncedThrough error :- $e', st);
      }
    }
  }

  static bool _isCallCustomType(IsmChatCustomMessageType? type) =>
      type == IsmChatCustomMessageType.oneToOneCall ||
      type == IsmChatCustomMessageType.audioCall ||
      type == IsmChatCustomMessageType.videoCall ||
      type == IsmChatCustomMessageType.groupCall;

  static String? _firstNonEmpty(String? a, String? b) {
    if (a != null && a.trim().isNotEmpty) return a;
    if (b != null && b.trim().isNotEmpty) return b;
    return a ?? b;
  }
}

/// Key-value storage with the methods of the Hive box it replaces, so code
/// written against `IsmChatDBWrapper.userDetailsBox` keeps working.
class IsmChatKeyValueBox {
  IsmChatKeyValueBox._(this._store);

  final IsmChatLocalStore _store;

  /// Value stored under [key], or null.
  Future<String?> get(String key) => _store.getValue(key);

  /// Values of [keys], in the same order (null for a missing key).
  Future<List<String?>> getAll(List<String> keys) => _store.getValues(keys);

  /// Every stored key.
  Future<List<String>> getAllKeys() => _store.getKeys();

  /// Stores [value] under [key].
  Future<void> put(String key, String value) => _store.putValue(key, value);

  /// Deletes [key].
  Future<void> delete(String key) => _store.deleteValues([key]);

  /// Deletes [keys].
  Future<void> deleteAll(List<String> keys) => _store.deleteValues(keys);

  /// Deletes every entry.
  Future<void> clear() => _store.clearValues();
}
