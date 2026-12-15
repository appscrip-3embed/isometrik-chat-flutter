import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/history_sync_tracker.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_bootstrap.dart';

/// Open-chat and scroll-up paging query params when Hive has thin vs full history.
void main() {
  Future<void> seedDbConversation(
    ChatTestContext ctx, {
    required Map<String, IsmChatMessageModel> messages,
  }) async {
    final conversation = directConversation(messages: messages);
    await ctx.db!.saveConversation(conversation: conversation);
    ctx.page
      ..conversation = conversation
      ..currentUser = me();
  }

  Map<String, IsmChatMessageModel> fullCache() => {
        for (var i = 0; i < IsmChatPageController.messagesApiPageLimit; i++)
          message(sentAt: 1000 + i, messageId: 'msg-$i').key:
              message(sentAt: 1000 + i, messageId: 'msg-$i'),
      };

  group('message history paging', () {
    chatTestWidgets(
      'thin cache → open sync omits lastMessageTimestamp',
      (tester, ctx) async {
        final only = message(sentAt: 9000, messageId: 'only-one');
        await tester.runAsync(
          () => seedDbConversation(ctx, messages: {only.key: only}),
        );
        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({
            'messages': [
              messageJson(messageId: 'only-one', sentAt: 9000),
              messageJson(messageId: 'older-1', sentAt: 8000),
            ],
          }),
        );

        await drive(tester, () => ctx.page.getMessagesFromDB(kDirectConversationId));
        await drive(tester, ctx.page.getMessagesFromAPI);

        final query =
            ctx.api.requestsTo('/chat/messages').last.url.queryParameters;
        expect(query['skip'], '0');
        expect(query.containsKey('lastMessageTimestamp'), isFalse);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'full cache with a synced-through mark → open sync starts from it',
      (tester, ctx) async {
        final map = fullCache();
        await tester.runAsync(() async {
          await seedDbConversation(ctx, messages: map);
          await ctx.db!.saveSyncedThrough(kDirectConversationId, 1019);
        });
        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({'messages': [messageJson(sentAt: 9999)]}),
        );

        await drive(tester, () => ctx.page.getMessagesFromDB(kDirectConversationId));
        await drive(tester, ctx.page.getMessagesFromAPI);

        final query =
            ctx.api.requestsTo('/chat/messages').last.url.queryParameters;
        expect(query['skip'], '0');
        expect(query['lastMessageTimestamp'], '1019');
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'full cache without a synced-through mark → latest page, then marks it',
      (tester, ctx) async {
        await tester.runAsync(
          () => seedDbConversation(ctx, messages: fullCache()),
        );
        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({
            'messages': [
              messageJson(messageId: 'newest', sentAt: 9999),
              messageJson(messageId: 'msg-19', sentAt: 1019),
            ],
          }),
        );

        await drive(tester, () => ctx.page.getMessagesFromDB(kDirectConversationId));
        await drive(tester, ctx.page.getMessagesFromAPI);

        final query =
            ctx.api.requestsTo('/chat/messages').last.url.queryParameters;
        expect(query['skip'], '0');
        expect(query.containsKey('lastMessageTimestamp'), isFalse);
        final mark = await drive(
          tester,
          () => ctx.db!.getSyncedThrough(kDirectConversationId),
        );
        expect(mark, 9999);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'live message after a dropped connection → sync starts below it, '
      'so messages missed while offline are fetched',
      (tester, ctx) async {
        // History synced through 1019, then the connection dropped and a
        // live message (5000) was stored on top of messages that never
        // arrived (2000-4000).
        final map = fullCache();
        final live = message(sentAt: 5000, messageId: 'live', sentByMe: false);
        map[live.key] = live;
        await tester.runAsync(() async {
          await seedDbConversation(ctx, messages: map);
          await ctx.db!.saveSyncedThrough(kDirectConversationId, 1019);
        });
        IsmChatHistorySyncTracker.connectionLost();
        expect(
          IsmChatHistorySyncTracker.recordLiveMessage(
            kDirectConversationId,
            5000,
          ),
          isNull,
        );
        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({
            'messages': [
              messageJson(messageId: 'live', sentAt: 5000),
              messageJson(messageId: 'missed-2', sentAt: 4000),
              messageJson(messageId: 'missed-1', sentAt: 2000),
            ],
          }),
        );

        await drive(tester, () => ctx.page.getMessagesFromDB(kDirectConversationId));
        await drive(tester, ctx.page.getMessagesFromAPI);

        final query =
            ctx.api.requestsTo('/chat/messages').last.url.queryParameters;
        expect(query['lastMessageTimestamp'], '1019');
        final ids = ctx.page.messages.map((m) => m.messageId).toList();
        expect(ids, containsAll(['missed-1', 'missed-2', 'live']));
        expect(ids.where((id) => id == 'live').length, 1);
        final mark = await drive(
          tester,
          () => ctx.db!.getSyncedThrough(kDirectConversationId),
        );
        expect(mark, 5000);

        // The held live row is not counted twice in the older-page offset:
        // 20 cached + 1 live already held + 2 new rows.
        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({'messages': [messageJson(sentAt: 500)]}),
        );
        await drive(
          tester,
          () => ctx.page.getMessagesFromAPI(forPagination: true),
        );
        expect(
          ctx.api.requestsTo('/chat/messages').last.url.queryParameters['skip'],
          '23',
        );
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'scroll pagination uses skip from real count and no timestamp',
      (tester, ctx) async {
        final only = message(sentAt: 5000, messageId: 'paginate-seed');
        await tester.runAsync(
          () => seedDbConversation(ctx, messages: {only.key: only}),
        );
        await drive(tester, () => ctx.page.getMessagesFromDB(kDirectConversationId));
        final expectedSkip = ctx.page.realMessageCountForPaging();

        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({
            'messages': [messageJson(messageId: 'older', sentAt: 4000)],
          }),
        );
        await drive(
          tester,
          () => ctx.page.getMessagesFromAPI(forPagination: true),
        );

        final query =
            ctx.api.requestsTo('/chat/messages').last.url.queryParameters;
        expect(query['skip'], '$expectedSkip');
        expect(query.containsKey('lastMessageTimestamp'), isFalse);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'skip advances by raw API rows, including rows filtered client-side',
      (tester, ctx) async {
        final seed = message(sentAt: 90000, messageId: 'seed');
        await tester.runAsync(
          () => seedDbConversation(ctx, messages: {seed.key: seed}),
        );
        await drive(tester, () => ctx.page.getMessagesFromDB(kDirectConversationId));

        // Full first page: 15 real + 5 reaction events (dropped by the VM).
        const limit = IsmChatPageController.messagesApiPageLimit;
        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({
            'messages': [
              for (var i = 0; i < 15; i++)
                messageJson(messageId: 'real-$i', sentAt: 80000 - i),
              for (var i = 0; i < 5; i++)
                messageJson(
                  messageId: 'react-$i',
                  sentAt: 70000 - i,
                  action: IsmChatActionEvents.reactionAdd.name,
                ),
            ],
          }),
        );
        await drive(tester, ctx.page.getMessagesFromAPI);
        expect(ctx.page.hasReachedOldestMessage, isFalse);

        final before = ctx.api.requestsTo('/chat/messages').length;
        await drive(
          tester,
          () => ctx.page.getMessagesFromAPI(forPagination: true),
        );
        // First older request (the stub repeats rows, so follow-ups may run).
        final query = ctx.api
            .requestsTo('/chat/messages')[before]
            .url
            .queryParameters;
        expect(query['skip'], '$limit');
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'short page marks history exhausted and stops older requests',
      (tester, ctx) async {
        final seed = message(sentAt: 5000, messageId: 'short-seed');
        await tester.runAsync(
          () => seedDbConversation(ctx, messages: {seed.key: seed}),
        );
        await drive(tester, () => ctx.page.getMessagesFromDB(kDirectConversationId));
        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({
            'messages': [messageJson(messageId: 'short-seed', sentAt: 5000)],
          }),
        );
        await drive(tester, ctx.page.getMessagesFromAPI);
        expect(ctx.page.hasReachedOldestMessage, isTrue);

        final before = ctx.api.requestsTo('/chat/messages').length;
        await drive(
          tester,
          () => ctx.page.getMessagesFromAPI(forPagination: true),
        );
        expect(ctx.api.requestsTo('/chat/messages').length, before);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'full forward sync (possible gap) pages down from the newest page',
      (tester, ctx) async {
        const limit = IsmChatPageController.messagesApiPageLimit;
        final map = <String, IsmChatMessageModel>{};
        for (var i = 0; i < limit; i++) {
          final m = message(sentAt: 1000 + i, messageId: 'old-$i');
          map[m.key] = m;
        }
        await tester.runAsync(() async {
          await seedDbConversation(ctx, messages: map);
          await ctx.db!.saveSyncedThrough(kDirectConversationId, 1000 + limit - 1);
        });
        await drive(tester, () => ctx.page.getMessagesFromDB(kDirectConversationId));

        // A whole page newer than the cache, newest first like the real API.
        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({
            'messages': [
              for (var i = 0; i < limit; i++)
                messageJson(messageId: 'new-$i', sentAt: 90000 - i),
            ],
          }),
        );
        await drive(tester, ctx.page.getMessagesFromAPI);

        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({
            'messages': [messageJson(messageId: 'gap-0', sentAt: 50000)],
          }),
        );
        await drive(
          tester,
          () => ctx.page.getMessagesFromAPI(forPagination: true),
        );
        final query =
            ctx.api.requestsTo('/chat/messages').last.url.queryParameters;
        // Not 40 (cache + page): rows between the page and the cache would be
        // skipped.
        expect(query['skip'], '$limit');
        // A full forward page proves nothing below it: the mark stays.
        final mark = await drive(
          tester,
          () => ctx.db!.getSyncedThrough(kDirectConversationId),
        );
        expect(mark, 1000 + limit - 1);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'all-duplicate older page keeps paging, bounded',
      (tester, ctx) async {
        const limit = IsmChatPageController.messagesApiPageLimit;
        final map = <String, IsmChatMessageModel>{};
        for (var i = 0; i < limit; i++) {
          final m = message(sentAt: 1000 + i, messageId: 'dup-$i');
          map[m.key] = m;
        }
        await tester.runAsync(() => seedDbConversation(ctx, messages: map));
        await drive(tester, () => ctx.page.getMessagesFromDB(kDirectConversationId));

        // Every page returns rows already cached.
        ctx.api.on(
          'GET',
          '/chat/messages',
          FakeResponse.json({
            'messages': [
              for (var i = limit - 1; i >= 0; i--)
                messageJson(messageId: 'dup-$i', sentAt: 1000 + i),
            ],
          }),
        );
        final before = ctx.api.requestsTo('/chat/messages').length;
        await drive(
          tester,
          () => ctx.page.getMessagesFromAPI(forPagination: true),
        );
        final requests =
            ctx.api.requestsTo('/chat/messages').skip(before).toList();
        // First request + 5 follow-ups, each one page further back.
        expect(requests.length, 6);
        expect(
          requests.map((r) => r.url.queryParameters['skip']),
          [for (var i = 1; i <= 6; i++) '${limit * i}'],
        );
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );
  });
}