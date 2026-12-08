import 'dart:io';

import 'package:flutter/widgets.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_bootstrap.dart';
import '../../helpers/ui_test_helpers.dart';

/// In-chat message search: server matches (newest first), ▲ / ▼ navigation,
/// paging, stale responses and the offline fallback.
void main() {
  Future<void> openChat(
    WidgetTester tester,
    ChatTestContext ctx,
    List<IsmChatMessageModel> loaded,
  ) async {
    final conversation =
        directConversation(messages: {for (final m in loaded) m.key: m});
    await tester.runAsync(
      () => ctx.db!.saveConversation(conversation: conversation),
    );
    ctx.page
      ..conversation = conversation
      ..currentUser = me();
    await drive(
      tester,
      () => ctx.page.getMessagesFromDB(kDirectConversationId),
    );
  }

  /// `searchTag` requests get [search]; history paging gets nothing older.
  void routeMessages(
    FakeChatApi api,
    Map<String, dynamic> Function(RecordedRequest request) search,
  ) {
    api.onDynamic('GET', '/chat/messages', (request) {
      if (request.url.queryParameters.containsKey('searchTag')) {
        return FakeResponse.json(search(request));
      }
      return FakeResponse.json({'messages': <Object>[]});
    });
  }

  Future<void> searchFor(
    WidgetTester tester,
    ChatTestContext ctx,
    String query,
  ) async {
    ctx.page.messageSearchTextController.text = query;
    ctx.page.onMessageSearchSubmitted(query);
    await pumpUntil(
      tester,
      () =>
          !ctx.page.isMessageSearchLoading &&
          !ctx.page.isJumpingToMatch &&
          ctx.page.messageSearchQuery == query,
    );
  }

  /// Flushes the delayed focus retry from [startMessageSearch].
  Future<void> finish(WidgetTester tester, ChatTestContext ctx) async {
    ctx.page.closeMessageSearch();
    await tester.pump(const Duration(seconds: 1));
  }

  group('in-chat message search', () {
    chatTestWidgets(
      'queries the server and focuses the newest match first',
      (tester, ctx) async {
        final oldest =
            message(body: 'Hey there', sentAt: 1000, messageId: 'm1');
        final middle = message(body: 'nothing', sentAt: 2000, messageId: 'm2');
        final newest = message(body: 'hey!', sentAt: 3000, messageId: 'm3');
        await openChat(tester, ctx, [oldest, middle, newest]);
        routeMessages(
          ctx.api,
          (_) => {
            'messages': [
              messageJson(messageId: 'm3', body: 'hey!', sentAt: 3000),
              messageJson(messageId: 'm1', body: 'Hey there', sentAt: 1000),
            ],
          },
        );

        ctx.page.startMessageSearch();
        expect(ctx.page.isInMessageSearch, isTrue);
        await searchFor(tester, ctx, 'hey');

        final query =
            ctx.api.requestsTo('/chat/messages').last.url.queryParameters;
        expect(query['searchTag'], 'hey');
        expect(query['skip'], '0');
        expect(
          ctx.page.messageSearchMatches.map((e) => e.messageId),
          ['m3', 'm1'],
        );
        expect(ctx.page.activeMatchIndex, 0);
        expect(ctx.page.activeMatchMessageId, 'm3');
        expect(ctx.page.messageSearchHasMore, isFalse);
        expect(ctx.page.canGoToNewerMatch, isFalse);
        expect(ctx.page.canGoToOlderMatch, isTrue);

        await drive(tester, ctx.page.goToOlderMatch);
        expect(ctx.page.activeMatchIndex, 1);
        expect(ctx.page.activeMatchMessageId, 'm1');
        expect(ctx.page.canGoToOlderMatch, isFalse);

        // Clamped at the oldest match.
        await drive(tester, ctx.page.goToOlderMatch);
        expect(ctx.page.activeMatchIndex, 1);

        await drive(tester, ctx.page.goToNewerMatch);
        expect(ctx.page.activeMatchMessageId, 'm3');

        await finish(tester, ctx);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'a full page marks more matches and pages them in by raw skip',
      (tester, ctx) async {
        await openChat(tester, ctx, [message(sentAt: 1, messageId: 'seed')]);
        const limit = 20;
        routeMessages(ctx.api, (request) {
          final skip = int.parse(request.url.queryParameters['skip'] ?? '0');
          if (skip == 0) {
            return {
              'messages': [
                for (var i = 0; i < limit; i++)
                  messageJson(
                    messageId: 'p1-$i',
                    body: 'hey $i',
                    sentAt: 10000 - i,
                  ),
              ],
            };
          }
          return {
            'messages': [
              for (var i = 0; i < 3; i++)
                messageJson(
                  messageId: 'p2-$i',
                  body: 'hey $i',
                  sentAt: 5000 - i,
                ),
            ],
          };
        });

        ctx.page.startMessageSearch();
        await searchFor(tester, ctx, 'hey');
        // Background prefetch settles the total.
        await pumpUntil(
          tester,
          () => ctx.page.messageSearchMatches.length == limit + 3,
        );

        final skips = ctx.api
            .requestsTo('/chat/messages')
            .where((r) => r.url.queryParameters.containsKey('searchTag'))
            .map((r) => r.url.queryParameters['skip'])
            .toList();
        expect(skips, ['0', '$limit']);
        expect(ctx.page.messageSearchHasMore, isFalse);
        expect(ctx.page.messageSearchMatches.last.messageId, 'p2-2');

        await finish(tester, ctx);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'a slower response for an older query is dropped',
      (tester, ctx) async {
        await openChat(tester, ctx, [message(sentAt: 1, messageId: 'seed')]);
        ctx.api.onDynamic('GET', '/chat/messages', (request) {
          final tag = request.url.queryParameters['searchTag'];
          if (tag == 'first') {
            return FakeResponse.json(
              {
                'messages': [messageJson(messageId: 'old-hit', body: 'first')],
              },
              delay: const Duration(milliseconds: 300),
            );
          }
          if (tag == 'second') {
            return FakeResponse.json({
              'messages': [messageJson(messageId: 'new-hit', body: 'second')],
            });
          }
          return FakeResponse.json({'messages': <Object>[]});
        });

        ctx.page
          ..startMessageSearch()
          ..onMessageSearchSubmitted('first');
        await searchFor(tester, ctx, 'second');
        await tester.pump(const Duration(milliseconds: 500));
        await settle(tester);

        expect(ctx.page.messageSearchQuery, 'second');
        expect(
          ctx.page.messageSearchMatches.map((e) => e.messageId),
          ['new-hit'],
        );

        await finish(tester, ctx);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'offline: falls back to loaded messages, newest first',
      (tester, ctx) async {
        await openChat(tester, ctx, [
          message(body: 'Hey one', sentAt: 1000, messageId: 'a'),
          message(body: 'unrelated', sentAt: 2000, messageId: 'b'),
          message(
            body: 'AttachmentMessage:Image',
            customType: IsmChatCustomMessageType.image,
            metaData: IsmChatMetaData(caption: 'hey photo'),
            sentAt: 3000,
            messageId: 'c',
          ),
        ]);
        ctx.api.throwOn(
          'GET',
          '/chat/messages',
          const SocketException('offline'),
        );

        ctx.page.startMessageSearch();
        await searchFor(tester, ctx, 'HEY');

        expect(
          ctx.page.messageSearchMatches.map((e) => e.messageId),
          ['c', 'a'],
        );
        expect(ctx.page.messageSearchHasMore, isFalse);

        await finish(tester, ctx);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );

    chatTestWidgets(
      'clearing the query and closing reset everything',
      (tester, ctx) async {
        await openChat(tester, ctx, [message(sentAt: 1, messageId: 'seed')]);
        routeMessages(
          ctx.api,
          (_) => {
            'messages': [messageJson(messageId: 'hit', body: 'hey')],
          },
        );

        ctx.page.startMessageSearch();
        await searchFor(tester, ctx, 'hey');
        expect(ctx.page.messageSearchMatches, isNotEmpty);

        ctx.page.onMessageSearchChanged('');
        expect(ctx.page.messageSearchQuery, isEmpty);
        expect(ctx.page.messageSearchMatches, isEmpty);
        expect(ctx.page.activeMatchIndex, -1);
        expect(ctx.page.isInMessageSearch, isTrue);

        ctx.page.closeMessageSearch();
        expect(ctx.page.isInMessageSearch, isFalse);
        expect(ctx.page.messageSearchTextController.text, isEmpty);

        await finish(tester, ctx);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );
  });

  group('scroll to a search match', scrollToFarMessageTests);
  group('search keeps the list still', searchKeepsListStillTests);

  group('IsmChatPageMessageSearchMixin helpers', () {
    test('searchableText uses captions and skips non-text types', () {
      expect(
        IsmChatPageMessageSearchMixin.searchableText(message(body: 'hi')),
        'hi',
      );
      expect(
        IsmChatPageMessageSearchMixin.searchableText(
          message(
            body: 'AttachmentMessage:Image',
            customType: IsmChatCustomMessageType.image,
            metaData: IsmChatMetaData(caption: 'cap'),
          ),
        ),
        'cap',
      );
      expect(
        IsmChatPageMessageSearchMixin.searchableText(
          message(
            body: 'AttachmentMessage:Image',
            customType: IsmChatCustomMessageType.image,
          ),
        ),
        isEmpty,
      );
    });
  });
}

/// Regression: the arrows highlighted the match but did not scroll to it when
/// its row was far off screen (not built yet).
void scrollToFarMessageTests() {
  chatTestWidgets(
    'scrollToMessage reaches a far, unbuilt row in the real chat list',
    (tester, ctx) async {
      await mountChatPageForUi(tester, ctx);
      // Tall rows (several lines) so a 72px-per-row estimate falls short.
      final messages = [
        for (var i = 0; i < 150; i++)
          message(
            body: i == 0
                ? 'far-target'
                : 'line one $i\nline two\nline three\nline four',
            sentAt: 1000 + i,
            messageId: 'row-$i',
          ),
      ];
      seedChatPageForUi(
        ctx.page,
        conversations: ctx.conversations,
        conversation: ctx.page.conversation,
        messages: messages,
      );
      await settle(tester);
      expect(_findBody('far-target'), findsNothing);

      final found = await drive(
        tester,
        () => ctx.page.scrollToMessage('row-0'),
      );
      await settle(tester);

      expect(found, isTrue);
      final target = _findBody('far-target');
      expect(target, findsOneWidget);
      final rect = tester.getRect(target);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(800));
    },
    setUpApi: (api) {
      api.registerSendDefaults();
      registerMqttForUiTests(api);
    },
  );
}

/// Regression: opening search (match bar + keyboard) slid the whole message
/// list up. The list now keeps its rows where they were.
void searchKeepsListStillTests() {
  chatTestWidgets(
    'opening search and the keyboard does not move the message list',
    (tester, ctx) async {
      addTearDown(tester.view.resetViewInsets);
      await mountChatPageForUi(tester, ctx);
      seedChatPageForUi(
        ctx.page,
        conversations: ctx.conversations,
        conversation: ctx.page.conversation,
        messages: [
          for (var i = 0; i < 60; i++)
            message(
              body: 'still-row-$i',
              sentAt: 1000 + i,
              messageId: 'still-$i',
            ),
        ],
      );
      await settle(tester);
      // A row far enough up to stay visible above the keyboard.
      final row = _findBody('still-row-55');
      expect(row, findsOneWidget);
      final before = tester.getRect(row).top;

      ctx.page.startMessageSearch();
      await settle(tester);
      tester.view.viewInsets =
          FakeViewPadding(bottom: 300 * tester.view.devicePixelRatio);
      await settle(tester);

      expect(find.byType(IsmChatUserListSearchBar), findsOneWidget);
      expect(tester.getRect(row).top, moreOrLessEquals(before, epsilon: 1));

      ctx.page.closeMessageSearch();
      await settle(tester);
    },
    setUpApi: (api) {
      api.registerSendDefaults();
      registerMqttForUiTests(api);
    },
  );
}

Finder _findBody(String text) => find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains(text),
    );
