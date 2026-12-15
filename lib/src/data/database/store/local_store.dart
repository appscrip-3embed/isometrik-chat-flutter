import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Which stored messages a conversation read loads.
///
/// [IsmChatDBWrapper.updateConversation] hands the loaded messages to its
/// `update` callback and saves only what changed among them: a message the
/// scope did not load is never deleted, and a message the callback adds is
/// inserted (or replaces the stored row with the same key). Pass a scope that
/// loads every message the callback reads or removes.
///
/// A store may load more than asked (the Hive store on web always loads the
/// whole conversation), never less.
@immutable
class IsmChatMessageScope {
  /// Only the rows matching any of the given storage keys, message ids or
  /// call meeting ids. With all three empty, no message is loaded.
  const IsmChatMessageScope.only({
    this.storageKeys = const {},
    this.messageIds = const {},
    this.meetingIds = const {},
  }) : loadsAll = false;

  const IsmChatMessageScope._all()
    : loadsAll = true,
      storageKeys = const {},
      messageIds = const {},
      meetingIds = const {};

  /// The rows that saving [message] can replace or merge with: its own
  /// storage keys and id, the thread root it replies to, and other bubbles of
  /// the same call. Matches what [IsmChatDBWrapper.storageKeyFor],
  /// [IsmChatDBWrapper.mergeCallMessageIntoMap] and the thread reply count
  /// update read.
  factory IsmChatMessageScope.forMessage(IsmChatMessageModel message) =>
      IsmChatMessageScope.forMessages([message]);

  /// [IsmChatMessageScope.forMessage] for several messages at once.
  factory IsmChatMessageScope.forMessages(
    Iterable<IsmChatMessageModel> messages,
  ) {
    final storageKeys = <String>{};
    final messageIds = <String>{};
    final meetingIds = <String>{};
    for (final message in messages) {
      final key = message.key;
      final id = message.messageId?.trim() ?? '';
      final root = message.threadRootId?.trim() ?? '';
      final meeting = message.meetingId ?? '';
      storageKeys.add(key);
      if (id.isNotEmpty) {
        storageKeys.add('$key:$id');
        messageIds.add(id);
      }
      if (root.isNotEmpty) messageIds.add(root);
      if (meeting.isNotEmpty) meetingIds.add(meeting);
    }
    return IsmChatMessageScope.only(
      storageKeys: storageKeys,
      messageIds: messageIds,
      meetingIds: meetingIds,
    );
  }

  /// The rows with these message ids.
  factory IsmChatMessageScope.messageIds(Iterable<String> ids) =>
      IsmChatMessageScope.only(
        messageIds: {
          for (final id in ids)
            if (id.trim().isNotEmpty) id.trim(),
        },
      );

  /// Every message of the conversation.
  static const IsmChatMessageScope all = IsmChatMessageScope._all();

  /// The conversation's details only, no message.
  static const IsmChatMessageScope none = IsmChatMessageScope.only();

  /// Whether every message is loaded.
  final bool loadsAll;

  /// Map keys the rows are stored under.
  final Set<String> storageKeys;

  /// Trimmed message ids.
  final Set<String> messageIds;

  /// Call meeting ids.
  final Set<String> meetingIds;

  /// Whether no message is loaded.
  bool get loadsNone =>
      !loadsAll &&
      storageKeys.isEmpty &&
      messageIds.isEmpty &&
      meetingIds.isEmpty;
}

/// A conversation read by [IsmChatLocalStore.read], plus what the store needs
/// to save only the changes later.
class IsmChatStoredConversation {
  const IsmChatStoredConversation(this.conversation, [this.snapshot]);

  /// Null when nothing is stored.
  final IsmChatConversationModel? conversation;

  /// Store-specific copy of what was read; opaque to callers.
  final Object? snapshot;
}

/// Storage behind [IsmChatDBWrapper].
///
/// `IsmChatSqliteStore` on Android, iOS, macOS, Windows and Linux;
/// `IsmChatHiveStore` on web (and to migrate older installs). Callers go
/// through [IsmChatDBWrapper], which orders writes per conversation.
abstract class IsmChatLocalStore {
  /// Short name for logs and events, such as `sqlite`.
  String get name;

  /// Whether a conversation is stored in the main box.
  Future<bool> hasConversation(String conversationId);

  /// Reads one conversation with the messages in [scope].
  ///
  /// For [IsmChatDbBox.pending] the result holds only messages, and is null
  /// when there are none. Set [forUpdate] when the result is passed to
  /// [write] as `previous`.
  Future<IsmChatStoredConversation> read(
    String conversationId, {
    required IsmChatDbBox box,
    IsmChatMessageScope scope = IsmChatMessageScope.all,
    bool forUpdate = false,
  });

  /// Every stored conversation with all its messages.
  Future<List<IsmChatConversationModel>> readAll();

  /// Every stored conversation without its message history.
  ///
  /// Each one holds at most the message its list preview points at (by
  /// `lastMessageDetails.messageId`) and, when its last action is
  /// `conversationDetailsUpdated`, its first stored message, which the model
  /// reads to rebuild that preview.
  Future<List<IsmChatConversationModel>> readSummaries();

  /// Saves [next].
  ///
  /// With [previous] (read with `forUpdate`), only what changed since that
  /// read is written: messages [previous] did not load stay as they are.
  /// Without it, [next] replaces the stored conversation and all its
  /// messages.
  Future<void> write(
    String conversationId,
    IsmChatConversationModel next, {
    required IsmChatDbBox box,
    IsmChatStoredConversation? previous,
  });

  /// Deletes a conversation with its messages, or its unsent messages.
  Future<void> delete(String conversationId, IsmChatDbBox box);

  /// Unsent messages grouped by conversation id, in stored order.
  Future<Map<String, IsmChatMessages>> readPending();

  /// Value stored under [key] in the key-value box.
  Future<String?> getValue(String key);

  /// Values of [keys], in the same order (null for a missing key).
  Future<List<String?>> getValues(List<String> keys);

  /// Every key of the key-value box.
  Future<List<String>> getKeys();

  /// Stores [value] under [key].
  Future<void> putValue(String key, String value);

  /// Deletes [keys] from the key-value box.
  Future<void> deleteValues(Iterable<String> keys);

  /// Deletes every key-value entry.
  Future<void> clearValues();

  /// Deletes all chat data: conversations, messages, unsent messages and the
  /// key-value box.
  Future<void> clear();

  /// Releases the store. It cannot be used afterwards.
  Future<void> close();
}

/// JSON helpers shared by the stores.
abstract final class IsmChatStoreCodec {
  /// Total JSON size above which parsing moves off the UI isolate.
  static const int backgroundDecodeThreshold = 256 * 1024;

  /// `jsonDecode` of each string; null for empty or invalid JSON.
  ///
  /// Large batches are parsed in a background isolate. Models are still
  /// built on the calling isolate: `fromMap` reads [IsmChatConfig] globals.
  static Future<List<Object?>> decodeAll(List<String?> raws) async {
    var total = 0;
    for (final raw in raws) {
      total += raw?.length ?? 0;
    }
    if (kIsWeb || total < backgroundDecodeThreshold) {
      return _decodeAllSync(raws);
    }
    try {
      return await compute(
        _decodeAllSync,
        raws,
        debugLabel: 'IsmChat DB decode',
      );
    } catch (_) {
      return _decodeAllSync(raws);
    }
  }

  static List<Object?> _decodeAllSync(List<String?> raws) => [
    for (final raw in raws)
      if (raw == null || raw.isEmpty) null else decodeOrNull(raw),
  ];

  /// `jsonDecode`, or null when [raw] is not valid JSON.
  static Object? decodeOrNull(String raw) {
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  /// [conversation]'s JSON map without its messages.
  static Map<String, dynamic> summaryMapOf(
    IsmChatConversationModel conversation,
  ) => conversation.copyWith(messages: const {}).toMap()..remove('messages');

  /// Builds a conversation from its decoded JSON; null for a row that is not
  /// a conversation (logged, never deleted).
  static IsmChatConversationModel? conversationFrom(
    Object? decoded,
    String conversationId,
  ) {
    try {
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('not a JSON object');
      }
      return IsmChatConversationModel.fromMap(decoded);
    } catch (e, st) {
      IsmChatLog.error(
        'IsmChat DB: skipped unreadable conversation $conversationId: $e',
        st,
      );
      return null;
    }
  }
}
