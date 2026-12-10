import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// The chat's message list: how it sizes itself, and how new messages and
/// receipts reach it without rebuilding the page or reading the chat back.
void main() {
  CustomScrollView messageList(WidgetTester tester) => tester.widget(
    find.descendant(
      of: find.byType(IsmChatPageView),
      matching: find.byWidgetPredicate(
        (widget) => widget is CustomScrollView && widget.reverse,
      ),
    ),
  );

  List<IsmChatMessageModel> older(int count) => [
    for (var i = 1; i <= count; i++)
      message(sentAt: i, body: 'older $i', messageId: 'old$i'),
  ];

  chatTestWidgets(
    'a short chat shrink-wraps; a long one fills the height, rows kept',
    (tester, ctx) async {
      await mountChatPageForUi(tester, ctx);
      final newest = message(sentAt: 5000, body: 'newest', messageId: 'new');
      ctx.page.messages = [newest];
      await settle(tester);
      expect(messageList(tester).shrinkWrap, isTrue);

      final row = find.byKey(ValueKey(newest.listWidgetKey));
      final stateBefore = tester.state(row);

      ctx.page.messages = [...older(60), newest];
      await settle(tester);
      expect(messageList(tester).shrinkWrap, isFalse);
      // The newest row moved to the other viewport with its state.
      expect(identical(tester.state(row), stateBefore), isTrue);

      ctx.page.messages = [newest];
      await settle(tester);
      expect(messageList(tester).shrinkWrap, isTrue);
    },
    setUpApi: (api) => api.registerSendDefaults(),
  );

  chatTestWidgets('receipts are copied onto the shown messages only', (
    tester,
    ctx,
  ) async {
    final shown = message(sentAt: 10, body: 'shown', messageId: 'id1')
      ..readByAll = false
      ..deliveredToAll = false;
    final other = message(sentAt: 20, body: 'other', messageId: 'id2');
    ctx.page
      ..conversation = directConversation()
      ..isMessagesLoading = false
      ..messages = [shown, other];
    final receipt = MessageStatus(userId: kOpponentId, timestamp: 30);
    final saved = shown.copyWith(
      body: 'stored body',
      readBy: [receipt],
      deliveredTo: [receipt],
      readByAll: true,
      deliveredToAll: true,
    );

    expect(
      ctx.page.applyReceiptsInMemory(kDirectConversationId, {'id1': saved}),
      isTrue,
    );
    final patched = ctx.page.messages.first;
    expect(patched.readByAll, isTrue);
    expect(patched.deliveredToAll, isTrue);
    expect(patched.readBy?.single.userId, kOpponentId);
    // Everything else stays as shown.
    expect(patched.body, 'shown');
    expect(patched.listWidgetKey, shown.listWidgetKey);
    expect(identical(ctx.page.messages.last, other), isTrue);

    // A message that is not in the list: the caller reloads instead.
    final before = ctx.page.messages.toList();
    expect(
      ctx.page.applyReceiptsInMemory(kDirectConversationId, {
        'id1': saved,
        'missing': saved,
      }),
      isFalse,
    );
    expect(ctx.page.messages, before);

    // Another chat is open: nothing to patch.
    expect(
      ctx.page.applyReceiptsInMemory('other-chat', {'missing': saved}),
      isTrue,
    );
    expect(ctx.page.messages, before);
  });

  chatTestWidgets('a read receipt updates the open chat without reloading it', (
    tester,
    ctx,
  ) async {
    await mountChatPageForUi(tester, ctx);
    final mine = message(sentAt: 2000, body: 'mine', messageId: 'mine-1')
      ..readByAll = false
      ..deliveredToAll = false;
    await tester.runAsync(() => ctx.db!.saveMessage(mine));
    await tester.runAsync(
      () => ctx.page.getMessagesFromDB(kDirectConversationId),
    );
    await settle(tester);
    expect(
      ctx.page.messages.singleWhere((m) => m.messageId == 'mine-1').readByAll,
      isFalse,
    );
    final reloads = ctx.page.messagesReplacedFromDb;

    unawaited(
      Get.find<IsmChatMqttController>().onMqttEvent(
        event: EventModel(
          topic: 'status',
          payload: {
            'action': IsmChatActionEvents.messageRead.name,
            'conversationId': kDirectConversationId,
            'messageId': 'mine-1',
            'userId': kOpponentId,
            'userName': kOpponentName,
            'sentAt': 2100,
          },
        ),
      ),
    );
    await pumpUntil(
      tester,
      () =>
          ctx.page.messages
              .singleWhere((m) => m.messageId == 'mine-1')
              .readByAll ==
          true,
    );
    await settle(tester);
    expect(ctx.page.messagesReplacedFromDb, reloads);

    final stored = await tester.runAsync(
      () => ctx.db!.getConversation(kDirectConversationId),
    );
    final row = stored?.messages?.values.singleWhere(
      (m) => m.messageId == 'mine-1',
    );
    expect(row?.readByAll, isTrue);
  }, setUpApi: (api) => api.registerSendDefaults());
}
