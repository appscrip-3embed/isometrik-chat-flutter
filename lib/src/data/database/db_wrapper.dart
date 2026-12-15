// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/history_sync_tracker.dart';
import 'package:path_provider/path_provider.dart';

/// Database wrapper for local data storage.
///
/// This class provides an abstraction layer over the Hive database (BoxCollection)
/// for storing chat data locally. It manages three main data boxes:
/// - User details box
/// - Conversation box
/// - Pending messages box
///
/// **Architecture:**
/// - Uses Hive (BoxCollection) for local storage
/// - Provides type-safe access to stored data
/// - Handles database initialization and box creation
///
/// **Usage:**
/// ```dart
/// // Create database instance (typically in app initialization)
/// final db = await IsmChatDBWrapper.create('chat_db');
///
/// // Save conversation
/// await db.saveConversation(conversation);
///
/// // Get conversations
/// final conversations = await db.getConversations();
/// ```
///
/// **Data Boxes:**
/// - `_userBox`: Stores user details
/// - `_conversationBox`: Stores conversation data
/// - `_pendingBox`: Stores pending messages (messages queued for sending)
///
/// **See Also:**
/// - [MODULE_DATA.md] - Data module documentation
/// - [ARCHITECTURE.md] - Architecture documentation
///
/// **Note:** Create this instance in the app's main function or during
/// SDK initialization to ensure the database is ready before use.
class IsmChatDBWrapper {
  /// Private constructor for creating a database wrapper instance.
  ///
  /// **Parameters:**
  /// - `collection`: The BoxCollection instance from Hive.
  ///
  /// **Note:** Use [create] factory method to create instances.
  IsmChatDBWrapper._create(this.collection);

  /// The Hive BoxCollection instance for this database.
  ///
  /// This collection manages all the data boxes (user, conversation, pending).
  /// It's initialized when the database is created.
  late final BoxCollection collection;

  /// Box name constant for user details storage.
  static const String _userBox = 'user';

  /// Box name constant for conversation storage.
  static const String _conversationBox = 'conversation';

  /// Box name constant for pending messages storage.
  static const String _pendingBox = 'pending';

  /// Box for storing user details.
  ///
  /// This box stores user information including profile data, online status,
  /// and other user-related metadata.
  late final CollectionBox<IsmChatConversationMap> userDetailsBox;

  /// Box for storing conversation data.
  ///
  /// This box stores all conversation information including conversation metadata,
  /// members, and associated messages.
  late final CollectionBox<IsmChatConversationMap> chatConversationBox;

  /// Box for storing pending messages.
  ///
  /// This box stores messages that are queued for sending (e.g., when offline
  /// or when network is unavailable). These messages are sent when connectivity
  /// is restored.
  late final CollectionBox<IsmChatMessageMap> pendingMessageBox;

  /// In-flight read-modify-save chains, one per conversation and box.
  ///
  /// MQTT message insert, delivery, and read all edit the same Hive document.
  /// A handler that read the document before another save finishes would write
  /// that stale copy back and drop the newer message. Callers that change
  /// messages should use [updateConversation] instead of get-then-save.
  final Map<String, Future<void>> _conversationWriteQueues = {};

  /// Bumped by [clearChatLocalDb]. A queued [updateConversation] that started
  /// before the clear drops its write, so the previous account's rows cannot
  /// reappear after logout.
  int _sessionEpoch = 0;

  Future<void> _createBox() async {
    var data = await Future.wait<dynamic>([
      Future.wait([
        collection.openBox<IsmChatConversationMap>(_userBox),
        collection.openBox<IsmChatConversationMap>(_conversationBox),
      ]),
      Future.wait([
        collection.openBox<IsmChatMessageMap>(_pendingBox),
      ]),
    ]);
    var boxes = data[0] as List<CollectionBox<IsmChatConversationMap>>;
    var boxes2 = data[1] as List<CollectionBox<IsmChatMessageMap>>;
    userDetailsBox = boxes[0];
    chatConversationBox = boxes[1];
    pendingMessageBox = boxes2[0];
  }

  /// Creates a new database wrapper instance.
  ///
  /// This factory method initializes the Hive database and creates all necessary
  /// boxes. It should be called during app initialization (typically in the
  /// main function or SDK initialization).
  ///
  /// **Parameters:**
  /// - `databaseName`: Optional database name. If not provided, uses the default
  ///   name from [IsmChatConfig.dbName].
  ///
  /// **Returns:**
  /// - `Future<IsmChatDBWrapper>`: The initialized database wrapper instance.
  ///
  /// **Example:**
  /// ```dart
  /// final db = await IsmChatDBWrapper.create('my_chat_db');
  /// ```
  ///
  /// **Platform Support:**
  /// - **Web**: Uses IndexedDB via Hive
  /// - **Mobile**: Uses file-based storage via Hive
  ///
  /// **Throws:**
  /// - May throw exceptions if database initialization fails.
  ///
  /// `directoryPath` is optional and exists for test injection: when given it
  /// replaces `getApplicationDocumentsDirectory()`, which has no
  /// implementation in `flutter test`. Tests pass a temporary directory.
  static Future<IsmChatDBWrapper> create([
    String? databaseName,
    String? directoryPath,
  ]) async {
    final dbName = databaseName ?? IsmChatConfig.dbName;
    BoxCollection? collection;
    // coverage:ignore-start
    // Web (IndexedDB) cannot run under `flutter test` on the VM.
    if (kIsWeb) {
      try {
        collection = await BoxCollection.open(
          dbName,
          {
            _userBox,
            _conversationBox,
            _pendingBox,
          },
        );
      } catch (_, __) {
        IsmChatLog.error('IsmChat DB Create Error :- $_', __);
      }
    } else {
      // coverage:ignore-end
      try {
        final basePath =
            directoryPath ?? (await getApplicationDocumentsDirectory()).path;
        final path = '$basePath/$dbName';
        collection = await BoxCollection.open(
          dbName,
          {
            _userBox,
            _conversationBox,
            _pendingBox,
          },
          path: path,
        );
        IsmChatLog.success(
          '[CREATED] - IsmChat databse at $path',
        );
        // coverage:ignore-start
        // Hive opens files lazily, so a broken path never fails here in tests.
      } catch (_, __) {
        IsmChatLog.error('IsmChat DB Create Error :- $_', __);
      }
    }
    if (collection == null) throw Exception('Error Creating IsmChat Database');
    // coverage:ignore-end
    final instance = IsmChatDBWrapper._create(collection);
    await instance._createBox();
    return instance;
  }

  Map<String, List<IsmChatMessageModel>> pendingMessages = {};

  Map<String, List<IsmChatMessageModel>> forwardMessages = {};

  /// delete chat Hive box
  Future<void> deleteChatLocalDb() async {
    if (IsmChatConfig.shouldSetupMqtt &&
        Get.isRegistered<IsmChatMqttController>()) {
      final mqttController = Get.find<IsmChatMqttController>();
      // Unconditionally: the connected flag is debounced, and a client that
      // is mid auto-reconnect would otherwise keep running. Both calls are
      // safe when the client is already down.
      mqttController.mqttHelper
          .unsubscribeTopics(mqttController.subscribedTopics);
      mqttController.mqttHelper.disconnect();
    }
    await clearChatLocalDb();
  }

  Future<void> clearChatLocalDb() async {
    _sessionEpoch++;
    IsmChatHistorySyncTracker.reset();
    await userDetailsBox.clear();
    await chatConversationBox.clear();
    await pendingMessageBox.clear();
    IsmChatLog.success('[CLEARED] - All entries are removed from database');
  }

  String _draftKey(String conversationId) =>
      '${IsmChatStrings.draftKeyPrefix}$conversationId';

  /// Storage key of the thread composer draft for one thread.
  static String threadDraftKey(String conversationId, String threadRootId) =>
      '${IsmChatStrings.threadDraftKeyPrefix}${conversationId}_$threadRootId';

  /// Composer draft saved for [conversationId], if any.
  ///
  /// Stored in the existing user box: adding a new box would not reach users
  /// on web, where Hive's IndexedDB schema is fixed at version 1.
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
          .where((key) =>
              key == _draftKey(conversationId) || key.startsWith(threadPrefix))
          .toList();
      if (keys.isNotEmpty) await userDetailsBox.deleteAll(keys);
    } catch (e, st) {
      IsmChatLog.error('IsmChat removeDrafts error :- $e', st);
    }
  }

  /// Soft-keyboard height saved for [orientation] (`portrait` / `landscape`).
  ///
  /// In the user box for the same reason as drafts (see [getDraft]).
  Future<double?> getKeyboardHeight(String orientation) async {
    try {
      final raw = await userDetailsBox
          .get('${IsmChatStrings.keyboardHeightKeyPrefix}$orientation');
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

  Future<List<IsmChatConversationModel>> getAllConversations() async {
    var keys = await chatConversationBox.getAllKeys();
    var conversations = await chatConversationBox.getAll(keys);

    if (conversations.isEmpty) {
      return [];
    }

    // One unreadable row must not empty the whole chat list. Bad rows are
    // skipped (and logged), never deleted.
    final decoded = await _decodeJsonStrings(conversations);
    final result = <IsmChatConversationModel>[];
    for (var i = 0; i < conversations.length; i++) {
      final conversation = _conversationFromDecoded(
        conversations[i],
        decoded[i],
        i < keys.length ? keys[i] : '',
      );
      if (conversation != null) result.add(conversation);
    }
    return result;
  }

  /// Total stored JSON size above which it is parsed off the UI isolate.
  ///
  /// Each conversation is one JSON document holding every cached message, so
  /// a busy chat or the whole list can be several MB.
  static const int _backgroundDecodeThreshold = 256 * 1024;

  /// `jsonDecode` of each string; null for empty or invalid JSON.
  ///
  /// Static so it can run in a background isolate (via `compute`). Only the
  /// JSON parse moves there; models are built on the main isolate because
  /// `fromMap` reads [IsmChatConfig] globals.
  static List<Object?> _jsonDecodeAll(List<String?> raws) => [
        for (final raw in raws)
          if (raw == null || raw.isEmpty) null else _jsonDecodeOrNull(raw),
      ];

  static Object? _jsonDecodeOrNull(String raw) {
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  Future<List<Object?>> _decodeJsonStrings(List<String?> raws) async {
    var total = 0;
    for (final raw in raws) {
      total += raw?.length ?? 0;
    }
    if (kIsWeb || total < _backgroundDecodeThreshold) {
      return _jsonDecodeAll(raws);
    }
    try {
      return await compute(
        _jsonDecodeAll,
        raws,
        debugLabel: 'IsmChat DB decode',
      );
    } catch (_) {
      return _jsonDecodeAll(raws);
    }
  }

  /// Builds one conversation from its decoded JSON; null for an empty or
  /// corrupt row.
  IsmChatConversationModel? _conversationFromDecoded(
    String? raw,
    Object? decoded,
    String key,
  ) {
    if (raw == null || raw.isEmpty) return null;
    try {
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('not a JSON object');
      }
      return IsmChatConversationModel.fromMap(decoded);
    } catch (e, st) {
      IsmChatLog.error(
        'IsmChat DB: skipped unreadable conversation $key: $e',
        st,
      );
      return null;
    }
  }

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
  Future<Map<String, IsmChatMessages>>
      getAllPendingMessagesByConversation() async {
    final keys = await pendingMessageBox.getAllKeys();
    if (keys.isEmpty) return {};
    final values = await pendingMessageBox.getAll(keys);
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

  /// Whether [conversationId] is stored in the main box.
  ///
  /// Skips decoding the stored JSON, which holds every cached message, so it
  /// is cheap enough to call on the send path before the bubble is shown.
  Future<bool> hasConversation(String conversationId) async {
    if (conversationId.isEmpty) return false;
    return await chatConversationBox.get(conversationId) != null;
  }

  Future<IsmChatConversationModel?> getConversation(
    String conversationId, {
    IsmChatDbBox dbBox = IsmChatDbBox.main,
  }) async {
    if (conversationId.isEmpty) return null;
    IsmChatConversationModel? conversations;
    String? map;
    Map<dynamic, dynamic>? messageMap;
    switch (dbBox) {
      case IsmChatDbBox.main:
        map = await chatConversationBox.get(conversationId);
        break;
      case IsmChatDbBox.pending:
        messageMap = await pendingMessageBox.get(conversationId);
        break;
    }

    if (dbBox == IsmChatDbBox.main) {
      if (map == null || map.isEmpty) return null;
      final decoded = await _decodeJsonStrings([map]);
      return _conversationFromDecoded(map, decoded.first, conversationId);
    }
    if (messageMap == null || messageMap.isEmpty) {
      return null;
    }
    conversations = IsmChatConversationModel(
      conversationId: conversationId,
      // Same decoding as the rest of the SDK, one bad row skipped.
      messages: messageMap.messageMap,
    );
    return conversations;
  }

  Future<bool> saveConversation({
    required IsmChatConversationModel conversation,
    IsmChatDbBox dbBox = IsmChatDbBox.main,
  }) async {
    if (conversation.conversationId == null ||
        conversation.conversationId!.trim().isEmpty) {
      return false;
    }

    try {
      switch (dbBox) {
        case IsmChatDbBox.main:
          await chatConversationBox.put(
                  conversation.conversationId ?? '', conversation.toJson())
              as Map<String, dynamic>?;
          break;
        case IsmChatDbBox.pending:
          await pendingMessageBox.put(
              conversation.conversationId ?? '',
              conversation.messages != null
                  ? {
                      for (var entry in conversation.messages!.entries)
                        entry.key: entry.value.toJson()
                    }
                  : {});
          break;
      }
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
  /// Reuse this for MQTT message insert, delivery, read, and status sync.
  /// A direct [getConversation] followed by [saveConversation] can overwrite a
  /// message that was inserted after the read started.
  Future<IsmChatConversationModel?> updateConversation({
    required String conversationId,
    required FutureOr<IsmChatConversationModel?> Function(
      IsmChatConversationModel? current,
    ) update,
    IsmChatDbBox dbBox = IsmChatDbBox.main,
  }) async {
    final id = conversationId.trim();
    if (id.isEmpty) return null;

    final epoch = _sessionEpoch;
    return _inConversationQueue(id, dbBox, () async {
      if (epoch != _sessionEpoch) return null;
      final current = await getConversation(id, dbBox: dbBox);
      final next = await update(current);
      if (next == null || epoch != _sessionEpoch) return null;
      final saved = await saveConversation(conversation: next, dbBox: dbBox);
      if (!saved) return null;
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
  /// The chat page records a generation before reading Hive and skips that
  /// snapshot when a newer save landed during the read.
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
          senderName: last.senderInfo?.userName ??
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
          members: last.members?.map((e) => e.memberName ?? '').toList() ??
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
          senderName: last.senderInfo?.userName ??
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
          members: last.members?.map((e) => e.memberName ?? '').toList() ??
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

  Future<IsmChatMessages?> getMessage(String conversationId,
      [IsmChatDbBox dbBox = IsmChatDbBox.main]) async {
    if (conversationId.isEmpty) {
      return null;
    }
    Map<String, IsmChatMessageModel>? messgges;
    switch (dbBox) {
      case IsmChatDbBox.main:
        var mainConversation =
            await getConversation(conversationId, dbBox: dbBox);
        if (mainConversation != null) {
          messgges = mainConversation.messages;
        }
        break;
      case IsmChatDbBox.pending:
        var pendingConversation =
            await getConversation(conversationId, dbBox: dbBox);
        if (pendingConversation != null) {
          messgges = pendingConversation.messages;
        }
        break;
    }
    return messgges;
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
    final incomingDurations = incoming.callDurations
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
      conversationId:
          _firstNonEmpty(incoming.conversationId, existing.conversationId),
      senderInfo: incoming.senderInfo ?? existing.senderInfo,
      initiatorId: _firstNonEmpty(incoming.initiatorId, existing.initiatorId),
      callDurations: incomingDurations.isNotEmpty
          ? incoming.callDurations
          : existing.callDurations,
    );
    merged = merged.copyWith(
      sentByMe: IsmChatMessageModel.resolveSentByMe(merged),
    );

    messages.removeWhere((_, value) =>
        value.meetingId == incoming.meetingId && value.isSdkCallBubbleMessage);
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
        final lastIsSameCall = last != null &&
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
      // the two. Also no full-DB decode per row (was getAllConversations()).
      await updateConversation(
        conversationId: conversationModel.conversationId ?? '',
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
        final remaining = Map<String, IsmChatMessageModel>.from(
          current.messages ?? const {},
        )..removeWhere(
            (key, value) => keys.contains(key) || sentAts.contains(value.sentAt),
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
  /// right after the delete. Deleting a missing key is a no-op, so the stored
  /// document (every message) is no longer decoded first.
  Future<void> removeConversation(String conversationId,
      [IsmChatDbBox dbBox = IsmChatDbBox.main]) async {
    if (conversationId.trim().isNotEmpty) {
      await _inConversationQueue(conversationId, dbBox, () async {
        switch (dbBox) {
          case IsmChatDbBox.main:
            await chatConversationBox.delete(conversationId);
          case IsmChatDbBox.pending:
            await pendingMessageBox.delete(conversationId);
        }
      });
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
