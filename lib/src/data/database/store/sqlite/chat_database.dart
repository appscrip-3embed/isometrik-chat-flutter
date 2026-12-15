import 'package:drift/drift.dart';

part 'chat_database.g.dart';

/// Stored conversations, one row each, without their messages.
///
/// [payload] is the conversation's JSON (`toMap()` minus `messages`), so a
/// field added to the model needs no schema change.
@DataClassName('ConversationRow')
class Conversations extends Table {
  TextColumn get id => text()();

  /// `lastMessageSentAt`, for ordering without decoding [payload].
  IntColumn get lastMessageAt => integer().withDefault(const Constant(0))();

  TextColumn get payload => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Messages of every conversation, one row each.
///
/// [box] separates the chat history (0) from unsent messages (1), the two
/// Hive boxes of earlier versions. [storageKey] is the key the message had
/// in that conversation's map (see `IsmChatDBWrapper.storageKeyFor`). Rows
/// keep their rowid when updated, so reading in rowid order gives the map's
/// insertion order as before.
@DataClassName('MessageRow')
@TableIndex(
  name: 'messages_by_message_id',
  columns: {#box, #conversationId, #messageId},
)
@TableIndex(
  name: 'messages_by_meeting_id',
  columns: {#box, #conversationId, #meetingId},
)
@TableIndex(
  name: 'messages_by_sent_at',
  columns: {#box, #conversationId, #sentAt},
)
class Messages extends Table {
  IntColumn get box => integer()();

  TextColumn get conversationId => text()();

  TextColumn get storageKey => text()();

  /// Trimmed `messageId`; null while a message is unsent.
  TextColumn get messageId => text().nullable()();

  /// `meetingId` of call bubbles, which are merged per meeting.
  TextColumn get meetingId => text().nullable()();

  IntColumn get sentAt => integer().withDefault(const Constant(0))();

  /// The message's JSON (`IsmChatMessageModel.toJson()`).
  TextColumn get payload => text()();

  @override
  Set<Column<Object>> get primaryKey => {box, conversationId, storageKey};
}

/// Small values: drafts, keyboard heights, the signed-in user and the like
/// (the "user" Hive box of earlier versions). Cleared on logout.
@DataClassName('KeyValueRow')
class KeyValues extends Table {
  @override
  String get tableName => 'key_values';

  TextColumn get key => text()();

  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Bookkeeping of the store itself, such as the Hive migration state.
/// Never cleared on logout.
@DataClassName('MetaRow')
class Meta extends Table {
  TextColumn get key => text()();

  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// The chat SDK's SQLite database.
///
/// Raise [schemaVersion] for every schema change and add the step to
/// [migration]; never edit a released step.
@DriftDatabase(tables: [Conversations, Messages, KeyValues, Meta])
class IsmChatSqliteDatabase extends _$IsmChatSqliteDatabase {
  IsmChatSqliteDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from > to) {
        // A newer SDK wrote this file and the app went back to an older
        // build (a rollback). Never misread its tables: the store starts a
        // new file instead (see IsmChatSqliteStore.open).
        throw IsmChatNewerSchemaException(from, to);
      }
      // Version 1 is the first schema: nothing to upgrade yet.
    },
  );
}

/// The database file was written by a newer SDK, with a schema this one
/// cannot read.
class IsmChatNewerSchemaException implements Exception {
  const IsmChatNewerSchemaException(this.stored, this.supported);

  /// Schema version of the file.
  final int stored;

  /// Newest schema version this SDK reads.
  final int supported;

  @override
  String toString() =>
      'IsmChat database schema $stored is newer than this SDK supports '
      '($supported)';
}
