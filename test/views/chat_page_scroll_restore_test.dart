import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// Reading position in the chat must survive opening a full page on top
/// (media preview, message info, profiles) and coming back.
void main() {
  const scrolledUpOffset = 600.0;

  Future<void> mountScrollableChat(
    WidgetTester tester,
    ChatTestContext ctx,
  ) async {
    final conv = directConversation();
    final history = [
      for (var i = 1; i <= 60; i++)
        message(body: 'history-$i', sentAt: 1000 + i, sentByMe: i.isEven),
    ];
    // Same history in DB and API, so any load the page starts on its own
    // lands on the same scrollable list.
    await tester.runAsync(() async {
      await ctx.db!.saveConversation(conversation: conv);
      for (final item in history) {
        await ctx.db!.saveMessage(item);
      }
    });
    ctx.conversations
      ..currentConversation = conv
      ..currentConversationId = kDirectConversationId;
    ctx.api.on(
      'GET',
      '/chat/messages',
      FakeResponse.json({
        'messages': [
          for (final item in history)
            messageJson(
              messageId: item.messageId!,
              body: item.body,
              sentAt: item.sentAt,
            ),
        ],
      }),
    );
    await pumpSdkScreen(tester, child: const IsmChatPageView());
    await pumpUntil(tester, () => !ctx.page.isMessagesLoading);
    seedChatPageForUi(
      ctx.page,
      conversations: ctx.conversations,
      conversation: conv,
      messages: history,
    );
    await settle(tester);
    // Nothing older to fetch, so scrolling up does not trigger pagination.
    ctx.page.hasReachedOldestMessage = true;
    ctx.page.messagesScrollController.jumpTo(scrolledUpOffset);
    await settle(tester);
    expect(ctx.page.messagesScrollController.offset, scrolledUpOffset);
  }

  ScrollController scroll(ChatTestContext ctx) =>
      ctx.page.messagesScrollController;

  chatTestWidgets('keeps scroll position after returning from a full page',
      (tester, ctx) async {
    await mountScrollableChat(tester, ctx);

    unawaited(IsmChatRoute.goToRoute(
      const Scaffold(body: Center(child: Text('covering-page'))),
    ));
    await settle(tester);
    expect(find.text('covering-page'), findsOneWidget);
    expect(scroll(ctx).positions, hasLength(1));

    IsmChatRoute.goBack();
    await settle(tester);

    expect(find.text('covering-page'), findsNothing);
    expect(scroll(ctx).positions, hasLength(1));
    expect(scroll(ctx).offset, scrolledUpOffset);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('keeps scroll position after returning from message info',
      (tester, ctx) async {
    await mountScrollableChat(tester, ctx);
    final target = ctx.page.messages.firstWhere((m) => m.sentByMe);

    unawaited(IsmChatRoute.goToRoute(
      IsmChatMessageInfo(message: target, isGroup: false),
    ));
    await settle(tester);
    expect(find.byType(IsmChatMessageInfo), findsOneWidget);

    IsmChatRoute.goBack();
    await settle(tester);

    expect(find.byType(IsmChatMessageInfo), findsNothing);
    expect(scroll(ctx).offset, scrolledUpOffset);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a chat page stacked on top takes the scroll controller',
      (tester, ctx) async {
    await mountScrollableChat(tester, ctx);

    unawaited(IsmChatRoute.goToRoute(const IsmChatPageView()));
    await settle(tester);
    // Only the top chat page's list may be attached to the shared controller.
    expect(scroll(ctx).positions, hasLength(1));

    IsmChatRoute.goBack();
    await settle(tester);
    expect(find.byType(IsmChatPageView), findsOneWidget);
    expect(scroll(ctx).positions, hasLength(1));
  }, setUpApi: (api) => api.registerSendDefaults());
}
