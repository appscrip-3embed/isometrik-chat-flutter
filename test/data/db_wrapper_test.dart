import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/hive_store.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/sqlite_store.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// [IsmChatDBWrapper] tests, run against both stores: SQLite (every
/// platform but web) and Hive (web, and the source of the migration).
///
/// Plain `test()` is used on purpose: file IO runs on the real event loop
/// here, so no `settle()` is needed.
void main() {
  _contract('sqlite', openTestDatabase);
  _contract('hive', openHiveTestDatabase);
}

/// Plants a conversation row that is not JSON.
Future<void> _putCorruptConversation(IsmChatDBWrapper db, String id) async {
  final store = db.debugStore;
  if (store is IsmChatSqliteStore) {
    await store.debugExecute(
      "INSERT INTO conversations VALUES (?, 0, '{not json')",
      [id],
    );
  } else {
    await (store as IsmChatHiveStore).debugPutRawConversation(id, '{not json');
  }
}

/// Plants an unreadable message under [storageKey] in a stored chat.
Future<void> _putCorruptMessage(
  IsmChatDBWrapper db,
  String conversationId,
  String storageKey,
) async {
  final store = db.debugStore;
  if (store is IsmChatSqliteStore) {
    await store.debugExecute(
      'INSERT INTO messages (box, conversation_id, storage_key, payload) '
      "VALUES (0, ?, ?, '{broken')",
      [conversationId, storageKey],
    );
  } else {
    final hive = store as IsmChatHiveStore;
    final raw = await hive.rawConversation(conversationId);
    final map = jsonDecode(raw!) as Map<String, dynamic>;
    (map['messages'] as Map<String, dynamic>)[storageKey] = '{broken';
    await hive.debugPutRawConversation(conversationId, jsonEncode(map));
  }
}

void _contract(String engine, Future<IsmChatDBWrapper> Function() open) =>
    group(engine, () {
  late IsmChatDBWrapper db;

  setUp(() async {
    configureChatSdk(useDatabase: true);
    db = await open();
  });
  tearDown(resetChatSdk);

  test('opens the $engine store', () {
    expect(db.storeName, engine);
  });

  if (engine == 'sqlite') {
    test('create() without a path uses path_provider and the default name',
        () async {
      final defaultDb = await IsmChatDBWrapper.create();
      expect(await defaultDb.getAllConversations(), isA<List>());
      expect(defaultDb.storeName, 'sqlite');
      await defaultDb.close();
    });
  }

  group('conversations', () {
    test('getAllConversations is empty for a new database', () async {
      expect(await db.getAllConversations(), isEmpty);
    });

    test('save + getConversation round-trips a 1-to-1 chat', () async {
      expect(await db.saveConversation(conversation: directConversation()),
          isTrue);
      final stored = await db.getConversation(kDirectConversationId);
      expect(stored?.isGroup, isFalse);
      expect(stored?.opponentDetails?.userId, kOpponentId);
      expect(await db.getAllConversations(), hasLength(1));
    });

    test('save + get round-trips a group chat with members', () async {
      await db.saveConversation(conversation: groupConversation());
      final stored = await db.getConversation(kGroupConversationId);
      expect(stored?.isGroup, isTrue);
      expect(stored?.members, hasLength(3));
      expect(stored?.conversationTitle, 'Test Group');
    });

    test('saveConversation rejects empty or null ids', () async {
      expect(
        await db.saveConversation(
            conversation: IsmChatConversationModel(conversationId: '  ')),
        isFalse,
      );
      expect(
        await db.saveConversation(conversation: IsmChatConversationModel()),
        isFalse,
      );
    });

    test('getConversation returns null for empty / unknown ids', () async {
      expect(await db.getConversation(''), isNull);
      expect(await db.getConversation('missing'), isNull);
      expect(
        await db.getConversation('missing', dbBox: IsmChatDbBox.pending),
        isNull,
      );
    });

    test('createAndUpdateConversation inserts first then merges', () async {
      await db.createAndUpdateConversation(directConversation());
      expect(await db.getConversation(kDirectConversationId), isNotNull);

      // Second conversation goes through the "not found → save" path.
      await db.createAndUpdateConversation(groupConversation());
      expect(await db.getAllConversations(), hasLength(2));

      // Existing conversation is merged, keeping stored messages.
      await db.saveMessage(message(sentAt: 11));
      await db.createAndUpdateConversation(
        groupConversation(title: 'Renamed').copyWith(
          conversationId: kDirectConversationId,
          isGroup: false,
        ),
      );
      final merged = await db.getConversation(kDirectConversationId);
      expect(merged?.conversationTitle, 'Renamed');
      expect(merged?.messages?.keys, contains('11'));
    });

    test('removeConversation deletes from main and pending boxes', () async {
      await db.saveConversation(conversation: directConversation());
      await db.saveMessage(message(sentAt: 1), IsmChatDbBox.pending);
      await db.removeConversation(kDirectConversationId);
      await db.removeConversation(
          kDirectConversationId, IsmChatDbBox.pending);
      expect(await db.getConversation(kDirectConversationId), isNull);
      expect(
        await db.getConversation(kDirectConversationId,
            dbBox: IsmChatDbBox.pending),
        isNull,
      );
      // Removing unknown ids is a no-op.
      await db.removeConversation('missing');
      await db.removeConversation('missing', IsmChatDbBox.pending);
    });

    test('clearChatLocalDb / deleteChatLocalDb wipe every box', () async {
      await db.saveConversation(conversation: directConversation());
      await db.clearChatLocalDb();
      expect(await db.getAllConversations(), isEmpty);
      await db.saveConversation(conversation: directConversation());
      await db.deleteChatLocalDb();
      expect(await db.getAllConversations(), isEmpty);
    });
  });

  group('messages', () {
    test('saveMessage ignores messages without ids', () async {
      await db.saveConversation(conversation: directConversation());
      await db.saveMessage(IsmChatMessageModel(
          body: 'x',
          customType: IsmChatCustomMessageType.text,
          sentAt: 1,
          sentByMe: true));
      await db.saveMessage(IsmChatMessageModel(
          body: 'x',
          customType: IsmChatCustomMessageType.text,
          sentAt: 1,
          sentByMe: true,
          messageId: ' ',
          conversationId: ' '));
      expect(await db.getMessage(kDirectConversationId), isEmpty);
    });

    test('saveMessage to main box requires an existing conversation',
        () async {
      await db.saveMessage(message(sentAt: 1));
      expect(await db.getMessage(kDirectConversationId), isNull);

      await db.saveConversation(conversation: directConversation());
      await db.saveMessage(message(sentAt: 1));
      await db.saveMessage(message(sentAt: 2, body: 'second'));
      final messages = await db.getMessage(kDirectConversationId);
      expect(messages?.keys, containsAll(['1', '2']));
    });

    test('pending box creates and appends to the pending conversation',
        () async {
      await db.saveMessage(message(sentAt: 1), IsmChatDbBox.pending);
      await db.saveMessage(message(sentAt: 2), IsmChatDbBox.pending);
      final pending =
          await db.getMessage(kDirectConversationId, IsmChatDbBox.pending);
      expect(pending, hasLength(2));
      final all = await db.getAllPendingMessages();
      expect(all, hasLength(2));
    });

    test('getAllPendingMessages is empty when nothing is queued', () async {
      expect(await db.getAllPendingMessages(), isEmpty);
    });

    test('getMessage returns null for empty id / missing conversation',
        () async {
      expect(await db.getMessage(''), isNull);
      expect(await db.getMessage('missing'), isNull);
      expect(await db.getMessage('missing', IsmChatDbBox.pending), isNull);
    });

    test('removePendingMessage removes matching sentAt from both boxes',
        () async {
      await db.saveMessage(message(sentAt: 1), IsmChatDbBox.pending);
      await db.saveMessage(message(sentAt: 2), IsmChatDbBox.pending);
      await db.removePendingMessage(
          kDirectConversationId, {'1': message(sentAt: 1)});
      expect(
        (await db.getMessage(kDirectConversationId, IsmChatDbBox.pending))
            ?.keys,
        ['2'],
      );

      await db.saveConversation(
        conversation:
            directConversation(messages: {'5': message(sentAt: 5)}),
      );
      await db.removePendingMessage(
        kDirectConversationId,
        {'5': message(sentAt: 5)},
        IsmChatDbBox.main,
      );
      expect(await db.getMessage(kDirectConversationId), isNotNull);

      // Unknown ids are ignored for both boxes.
      await db.removePendingMessage('missing', {});
      await db.removePendingMessage('missing', {}, IsmChatDbBox.main);
    });

    test('clearAllMessage empties messages and blocked banner', () async {
      await db.saveConversation(
        conversation: directConversation(
          messages: {'1': message(sentAt: 1)},
          metaData: IsmChatMetaData(blockedMessage: message(sentAt: 9)),
        ),
      );
      await db.saveConversation(
        conversation: (await db.getConversation(kDirectConversationId))!
            .copyWith(
          lastMessageDetails: LastMessageDetails(
            showInConversation: true,
            sentAt: 1,
            senderName: kMeName,
            messageType: 0,
            messageId: 'msg-1',
            conversationId: kDirectConversationId,
            body: 'preview',
            sentByMe: true,
          ),
          lastMessageSentAt: 1,
        ),
      );
      await db.clearAllMessage(conversationId: kDirectConversationId);
      final cleared = await db.getConversation(kDirectConversationId);
      expect(cleared?.messages, isEmpty);
      expect(cleared?.lastMessageDetails?.body, isEmpty);
      expect(cleared?.lastMessageDetails?.sentAt, 1);
      expect(cleared?.lastMessageSentAt, 1);
      // Unknown conversation is a no-op.
      await db.clearAllMessage(conversationId: 'missing');
    });
  });

  group('purgeBlockUnblockAndRefreshLastMessage', () {
    test('no-ops for blank, missing and message-less conversations',
        () async {
      await db.purgeBlockUnblockAndRefreshLastMessage(' ');
      await db.purgeBlockUnblockAndRefreshLastMessage('missing');
      await db.saveConversation(conversation: directConversation());
      await db.purgeBlockUnblockAndRefreshLastMessage(kDirectConversationId);
      expect(
          (await db.getConversation(kDirectConversationId))?.messages,
          isEmpty);
    });

    test('removes banners and rebuilds last message from scratch', () async {
      await db.saveConversation(
        conversation: directConversation(messages: {
          '1': message(sentAt: 1, body: 'real'),
          '2': message(
              sentAt: 2, customType: IsmChatCustomMessageType.block),
          '3': message(
              sentAt: 3, customType: IsmChatCustomMessageType.unblock),
          '4': message(
              sentAt: 4, customType: IsmChatCustomMessageType.date),
        }),
      );
      await db.purgeBlockUnblockAndRefreshLastMessage(kDirectConversationId);
      final c = await db.getConversation(kDirectConversationId);
      expect(c?.messages?.keys, unorderedEquals(['1', '4']));
      expect(c?.lastMessageDetails?.body, 'real');
      expect(c?.lastMessageSentAt, 1);
    });

    test('updates an existing lastMessageDetails via copyWith', () async {
      await db.saveConversation(
        conversation: directConversation(messages: {
          '1': message(sentAt: 1, body: 'kept'),
          '2': message(
              sentAt: 2, customType: IsmChatCustomMessageType.block),
        }).copyWith(
          lastMessageDetails: LastMessageDetails(
            showInConversation: true,
            sentAt: 2,
            senderName: 'x',
            messageType: 0,
            messageId: 'old',
            conversationId: kDirectConversationId,
            body: 'You blocked',
            sentByMe: true,
          ),
        ),
      );
      await db.purgeBlockUnblockAndRefreshLastMessage(kDirectConversationId);
      final c = await db.getConversation(kDirectConversationId);
      expect(c?.lastMessageDetails?.body, 'kept');
      expect(c?.lastMessageDetails?.messageId, 'msg-1');
    });

    test('keeps old last message when only banners remain', () async {
      await db.saveConversation(
        conversation: directConversation(messages: {
          '2': message(
              sentAt: 2, customType: IsmChatCustomMessageType.block),
          '3': message(
              sentAt: 3,
              customType: IsmChatCustomMessageType.conversationCreated),
        }),
      );
      await db.purgeBlockUnblockAndRefreshLastMessage(kDirectConversationId);
      final c = await db.getConversation(kDirectConversationId);
      expect(c?.messages?.keys, ['3']);
      expect(c?.lastMessageDetails, isNull);
    });
  });

  group('upsertCallMessage', () {
    IsmChatMessageModel call(String action, int sentAt,
            {List<CallDuration>? durations}) =>
        IsmChatMessageModel(
          body: '',
          sentAt: sentAt,
          customType: IsmChatCustomMessageType.audioCall,
          sentByMe: false,
          meetingId: 'meet-1',
          action: action,
          messageId: 'call-$sentAt',
          conversationId: kDirectConversationId,
          callDurations: durations,
        );

    test('ignores messages without a conversation or stored chat', () async {
      await db.upsertCallMessage(IsmChatMessageModel(
          body: '',
          sentAt: 1,
          customType: IsmChatCustomMessageType.audioCall,
          sentByMe: true));
      await db.upsertCallMessage(call('meetingCreated', 1));
      expect(await db.getAllConversations(), isEmpty);
    });

    test('keeps one row per meeting and syncs last message preview',
        () async {
      await db.saveConversation(
        conversation: directConversation().copyWith(
          lastMessageDetails: LastMessageDetails(
            showInConversation: true,
            sentAt: 10,
            senderName: '',
            messageType: 0,
            messageId: 'call-10',
            conversationId: kDirectConversationId,
            body: '',
            sentByMe: false,
            customType: IsmChatCustomMessageType.audioCall,
          ),
        ),
      );
      await db.upsertCallMessage(call('meetingCreated', 10));
      await db.upsertCallMessage(call(
        'meetingEndedDueToNoUserPublishing',
        20,
        durations: [
          CallDuration(memberId: kMeId, durationInMilliseconds: 5000),
        ],
      ));
      final c = await db.getConversation(kDirectConversationId);
      expect(c?.messages, hasLength(1));
      expect(c?.messages?.values.single.sentAt, 10);
      expect(c?.lastMessageDetails?.action,
          'meetingEndedDueToNoUserPublishing');
      expect(c?.lastMessageDetails?.meetingId, 'meet-1');
    });

    test('pending box upsert works the same way', () async {
      await db.saveMessage(message(sentAt: 1), IsmChatDbBox.pending);
      await db.upsertCallMessage(call('meetingCreated', 5),
          IsmChatDbBox.pending);
      final pending =
          await db.getMessage(kDirectConversationId, IsmChatDbBox.pending);
      expect(pending?.keys, containsAll(['1', '5']));
    });
  });

  group('drafts', () {
    test('save + get round-trips text and the reply message', () async {
      final reply = message(body: 'original');
      await db.saveDraft(
        kDirectConversationId,
        IsmChatDraftModel(text: 'hello @Mr. Ajay', replyMessage: reply),
      );
      final draft = await db.getDraft(kDirectConversationId);
      expect(draft?.text, 'hello @Mr. Ajay');
      expect(draft?.replyMessage?.messageId, reply.messageId);
      expect(draft?.replyMessage?.body, 'original');
    });

    test('a reply with no text is still a draft', () async {
      await db.saveDraft(
        kDirectConversationId,
        IsmChatDraftModel(text: '', replyMessage: message()),
      );
      expect(await db.getDraft(kDirectConversationId), isNotNull);
    });

    test('empty or null draft deletes the stored one', () async {
      await db.saveDraft(
        kDirectConversationId,
        const IsmChatDraftModel(text: 'hi'),
      );
      await db.saveDraft(
        kDirectConversationId,
        const IsmChatDraftModel(text: '   '),
      );
      expect(await db.getDraft(kDirectConversationId), isNull);
      await db.saveDraft(
        kDirectConversationId,
        const IsmChatDraftModel(text: 'hi'),
      );
      await db.saveDraft(kDirectConversationId, null);
      expect(await db.getDraft(kDirectConversationId), isNull);
    });

    test('getAllDrafts returns only drafts, keyed by conversation id',
        () async {
      await db.userDetailsBox.put(IsmChatStrings.userData, '{}');
      await db.saveDraft('a', const IsmChatDraftModel(text: 'one'));
      await db.saveDraft('b', const IsmChatDraftModel(text: 'two'));
      final drafts = await db.getAllDrafts();
      expect(drafts.keys, unorderedEquals(['a', 'b']));
      expect(drafts['b']?.text, 'two');
    });

    test('removeConversation and clearChatLocalDb drop drafts', () async {
      await db.saveConversation(conversation: directConversation());
      await db.saveDraft(
        kDirectConversationId,
        const IsmChatDraftModel(text: 'x'),
      );
      await db.removeConversation(kDirectConversationId);
      expect(await db.getDraft(kDirectConversationId), isNull);

      await db.saveDraft('other', const IsmChatDraftModel(text: 'y'));
      await db.clearChatLocalDb();
      expect(await db.getAllDrafts(), isEmpty);
    });
  });

  group('pre-launch hardening', () {
    test('pending rows from every conversation are returned', () async {
      for (final id in ['c1', 'c2', 'c3']) {
        await db.saveMessage(
          message(sentAt: 1, conversationId: id, messageId: ''),
          IsmChatDbBox.pending,
        );
      }
      await db.saveMessage(
        message(sentAt: 2, conversationId: 'c2', messageId: ''),
        IsmChatDbBox.pending,
      );
      final grouped = await db.getAllPendingMessagesByConversation();
      expect(grouped.keys, unorderedEquals(['c1', 'c2', 'c3']));
      expect(grouped['c2'], hasLength(2));
      // Same `sentAt` key in three chats: none is lost in the flat map.
      expect(await db.getAllPendingMessages(), hasLength(4));
    });

    test('a corrupt conversation row is skipped, the rest still load',
        () async {
      await db.saveConversation(conversation: directConversation());
      await _putCorruptConversation(db, 'broken');
      final all = await db.getAllConversations();
      expect(all.map((c) => c.conversationId), [kDirectConversationId]);
      expect(await db.getConversation('broken'), isNull);
    });

    test('a corrupt message row does not drop its conversation', () async {
      await db.saveConversation(conversation: directConversation());
      await db.saveMessage(message(sentAt: 10));
      await _putCorruptMessage(db, kDirectConversationId, '11');
      final stored = await db.getConversation(kDirectConversationId);
      expect(stored?.messages?.keys, ['10']);
    });

    test('list sync running alongside an incoming message keeps it',
        () async {
      await db.saveConversation(conversation: directConversation());
      // Both start together, as on reconnect: list sync + MQTT insert.
      await Future.wait([
        db.createAndUpdateConversation(directConversation()),
        db.saveMessage(message(sentAt: 77)),
        db.createAndUpdateConversation(directConversation()),
      ]);
      final stored = await db.getConversation(kDirectConversationId);
      expect(stored?.messages?.containsKey('77'), isTrue);
    });

    test('removePendingMessage on the main box keeps conversation metadata',
        () async {
      await db.saveConversation(
        conversation: groupConversation(title: 'Keep me'),
      );
      await db.saveMessage(
        message(sentAt: 5, conversationId: kGroupConversationId),
      );
      await db.removePendingMessage(
        kGroupConversationId,
        {'5': message(sentAt: 5, conversationId: kGroupConversationId)},
        IsmChatDbBox.main,
      );
      final stored = await db.getConversation(kGroupConversationId);
      expect(stored?.conversationTitle, 'Keep me');
      expect(stored?.members, hasLength(3));
      expect(stored?.messages?.containsKey('5'), isFalse);
    });

    test('stored attachments drop bytes when the file can be re-read',
        () async {
      final bytes = Uint8List.fromList(List<int>.filled(64, 7));
      await db.saveConversation(conversation: directConversation());
      await db.saveMessage(
        message(
          sentAt: 20,
          attachments: [
            AttachmentModel(
              mediaUrl: 'https://cdn.test/a.jpg',
              bytes: bytes,
              attachmentType: IsmChatMediaType.image,
            ),
          ],
        ),
      );
      // No other source: bytes are the only copy and are kept.
      await db.saveMessage(
        message(
          sentAt: 21,
          attachments: [
            AttachmentModel(bytes: bytes, attachmentType: IsmChatMediaType.image),
          ],
        ),
      );
      final stored = await db.getConversation(kDirectConversationId);
      expect(stored?.messages?['20']?.attachments?.first.bytes, isEmpty);
      expect(stored?.messages?['21']?.attachments?.first.bytes, bytes);
    });
  });

  group('session epoch', () {
    test('a queued write that started before clearChatLocalDb is dropped',
        () async {
      await db.saveConversation(conversation: directConversation());
      final gate = Completer<void>();
      // Holds the per-conversation queue, like a slow MQTT handler.
      final slow = db.updateConversation(
        conversationId: kDirectConversationId,
        update: (current) async {
          await gate.future;
          return current?.copyWith(conversationTitle: 'stale');
        },
      );
      // Queued behind it, started before logout.
      final queued = db.saveMessage(message(sentAt: 42));
      await db.clearChatLocalDb();
      gate.complete();
      expect(await slow, isNull);
      await queued;
      expect(await db.getConversation(kDirectConversationId), isNull);
    });

    test('writes after the clear still work', () async {
      await db.clearChatLocalDb();
      await db.saveConversation(conversation: directConversation());
      await db.saveMessage(message(sentAt: 7));
      final stored = await db.getConversation(kDirectConversationId);
      expect(stored?.messages?.containsKey('7'), isTrue);
    });
  });
});
