import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/data/database/store/sqlite/sqlite_store.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// What the SQLite store does beyond the shared contract: loading only the
/// rows a change needs, and writing only what changed.
void main() {
  late IsmChatDBWrapper db;
  late IsmChatSqliteStore store;

  setUp(() async {
    configureChatSdk(useDatabase: true);
    db = await openTestDatabase();
    store = db.debugStore as IsmChatSqliteStore;
  });
  tearDown(resetChatSdk);

  Future<void> seed(int count) => db.saveConversation(
    conversation: directConversation(
      messages: {
        for (var i = 1; i <= count; i++)
          '$i': message(sentAt: i, body: 'm$i', messageId: 'id$i'),
      },
    ),
  );

  test('a scoped read loads only the matching rows', () async {
    await seed(50);
    final read = await db.getConversation(
      kDirectConversationId,
      scope: const IsmChatMessageScope.only(
        storageKeys: {'3'},
        messageIds: {'id7'},
      ),
    );
    expect(read?.messages?.keys, ['3', '7']);
    expect(read?.conversationTitle, directConversation().conversationTitle);

    final none = await db.getConversation(
      kDirectConversationId,
      scope: IsmChatMessageScope.none,
    );
    expect(none?.messages, isEmpty);
    expect(none?.opponentDetails?.userId, kOpponentId);
  });

  test('a scoped update never deletes rows it did not load', () async {
    await seed(20);
    await db.updateConversation(
      conversationId: kDirectConversationId,
      scope: IsmChatMessageScope.forMessage(message(sentAt: 5)),
      // Returns only what it loaded plus one new row.
      update: (current) => current!.copyWith(
        messages: {
          ...?current.messages,
          '99': message(sentAt: 99, body: 'new', messageId: 'id99'),
        },
      ),
    );
    final all = await db.getConversation(kDirectConversationId);
    expect(all?.messages, hasLength(21));
    expect(all?.messages?['99']?.body, 'new');
  });

  test('a scoped update deletes a loaded row the callback dropped', () async {
    await seed(5);
    await db.updateConversation(
      conversationId: kDirectConversationId,
      scope: IsmChatMessageScope.messageIds(const ['id2']),
      update: (current) => current!.copyWith(messages: {}),
    );
    final all = await db.getConversation(kDirectConversationId);
    expect(all?.messages?.keys, ['1', '3', '4', '5']);
  });

  test('an edited message keeps its place; new ones go last', () async {
    await seed(3);
    await db.updateConversation(
      conversationId: kDirectConversationId,
      update: (current) {
        final messages = Map<String, IsmChatMessageModel>.from(
          current!.messages!,
        );
        messages
          ..remove('2')
          ..['2'] = messages['1']!.copyWith(body: 'moved in map')
          ..['1'] = messages['1']!.copyWith(body: 'edited')
          ..['4'] = message(sentAt: 4, messageId: 'id4');
        return current.copyWith(messages: messages);
      },
    );
    final all = await db.getConversation(kDirectConversationId);
    expect(all?.messages?.keys, ['1', '2', '3', '4']);
    expect(all?.messages?['1']?.body, 'edited');
  });

  test('a message edited in place by the callback is saved', () async {
    await seed(2);
    await db.updateConversation(
      conversationId: kDirectConversationId,
      scope: IsmChatMessageScope.messageIds(const ['id1']),
      update: (current) {
        // Receipts mutate the loaded object and hand the same map back.
        final row = current!.messages!['1']!;
        (row.readBy ??= []).add(MessageStatus(userId: 'u2', timestamp: 7));
        return current;
      },
    );
    final stored = await db.getConversation(kDirectConversationId);
    expect(stored?.messages?['1']?.readBy?.single.userId, 'u2');
  });

  test('summaries carry only the preview row', () async {
    await db.saveConversation(
      conversation:
          directConversation(
            messages: {
              for (var i = 1; i <= 30; i++)
                '$i': message(sentAt: i, body: 'm$i', messageId: 'id$i'),
            },
          ).copyWith(
            lastMessageDetails: LastMessageDetails(
              sentByMe: false,
              showInConversation: true,
              sentAt: 30,
              senderName: '',
              messageType: 0,
              messageId: ' id30 ',
              conversationId: kDirectConversationId,
              body: 'm30',
            ),
          ),
    );
    await db.saveConversation(conversation: groupConversation());
    final summaries = await db.getConversationSummaries();
    final byId = {for (final c in summaries) c.conversationId: c};
    expect(byId[kDirectConversationId]?.messages?.keys, ['30']);
    expect(byId[kGroupConversationId]?.messages, isEmpty);
  });

  test('a details-update preview is rebuilt the same from a summary', () async {
    final conversation =
        directConversation(
          messages: {
            '5': message(sentAt: 5, body: 'oldest stored', messageId: 'id5'),
            '9': message(sentAt: 9, body: 'newest', messageId: 'id9'),
          },
        ).copyWith(
          lastMessageDetails: LastMessageDetails(
            sentByMe: false,
            showInConversation: true,
            sentAt: 9,
            senderName: '',
            messageType: 0,
            messageId: '',
            conversationId: kDirectConversationId,
            body: '',
            action: IsmChatActionEvents.conversationDetailsUpdated.name,
          ),
        );
    await db.saveConversation(conversation: conversation);

    final full = await db.getConversation(kDirectConversationId);
    final none = await db.getConversation(
      kDirectConversationId,
      scope: IsmChatMessageScope.none,
    );
    final summary = (await db.getConversationSummaries()).single;
    expect(full?.lastMessageDetails?.body, 'oldest stored');
    expect(
      none?.lastMessageDetails?.toMap(),
      full?.lastMessageDetails?.toMap(),
    );
    expect(
      summary.lastMessageDetails?.toMap(),
      full?.lastMessageDetails?.toMap(),
    );
  });

  test('unsent messages exist while any row does, loaded or not', () async {
    await db.saveMessage(
      message(sentAt: 1, messageId: ''),
      IsmChatDbBox.pending,
    );
    final scoped = await db.getConversation(
      kDirectConversationId,
      dbBox: IsmChatDbBox.pending,
      scope: IsmChatMessageScope.messageIds(const ['nothing']),
    );
    expect(scoped, isNotNull);
    expect(scoped?.messages, isEmpty);
    await db.removeConversation(kDirectConversationId, IsmChatDbBox.pending);
    expect(
      await db.getConversation(
        kDirectConversationId,
        dbBox: IsmChatDbBox.pending,
      ),
      isNull,
    );
  });

  test('saving an unchanged conversation writes nothing', () async {
    await seed(3);
    final before = await store.counts();
    final saved = await db.updateConversation(
      conversationId: kDirectConversationId,
      update: (current) => current,
    );
    expect(saved, isNotNull);
    expect(await store.counts(), before);
  });
}
