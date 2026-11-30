import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// The chat list must show a new message or unread count right away. It must
/// not wait for a full database reload or a slow request, and an older reload
/// must never bring back the previous text or count.
void main() {
  String chatId(int i) => 'chat-$i';

  /// Stores [chats] conversations. Chat 0 is the newest, with the preview
  /// "old 0" and nothing unread.
  Future<void> seed(
    ChatTestContext ctx, {
    int chats = 4,
    int messages = 3,
  }) async {
    for (var c = 0; c < chats; c++) {
      final rows = <String, IsmChatMessageModel>{};
      for (var m = 0; m < messages; m++) {
        final sentAt = 1000000 - c * 1000 + m;
        rows['$sentAt'] = message(
          body: m == messages - 1 ? 'old $c' : 'row $m',
          sentAt: sentAt,
          messageId: 'old-$c-$m',
          conversationId: chatId(c),
        );
      }
      final last = rows.values.last;
      await ctx.db!.saveConversation(
        conversation: directConversation(
          conversationId: chatId(c),
          messages: rows,
        ).copyWith(
          unreadMessagesCount: 0,
          lastMessageDetails: LastMessageDetails(
            showInConversation: true,
            sentAt: last.sentAt,
            senderName: kMeName,
            messageType: 0,
            messageId: last.messageId ?? '',
            conversationId: chatId(c),
            body: last.body,
            sentByMe: true,
            customType: IsmChatCustomMessageType.text,
            reactionType: '',
          ),
        ),
      );
    }
    await ctx.conversations.getConversationsFromDB();
  }

  IsmChatConversationModel row(ChatTestContext ctx, int chat) =>
      ctx.conversations.conversations
          .firstWhere((c) => c.conversationId == chatId(chat));

  String? preview(ChatTestContext ctx, int chat) =>
      row(ctx, chat).lastMessageDetails?.body;

  Future<void> until(bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!done()) {
      if (DateTime.now().isAfter(deadline)) fail('Timed out');
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  Future<void> receive(int chat, String id, {int sentAt = 2000000}) =>
      Get.find<IsmChatMqttController>().onMqttEvent(
        event: EventModel(
          topic: 'msg',
          payload: {
            ...messageJson(
              messageId: id,
              body: id,
              senderId: kOpponentId,
              sentAt: sentAt,
              conversationId: chatId(chat),
            ),
            'action': 'chatMessageSent',
          },
        ),
      );

  /// Opens [chat] on the shared chat page controller.
  void openChat(
    ChatTestContext ctx,
    int chat, {
    List<IsmChatMessageModel>? messages,
  }) {
    ctx.page
      ..conversation = row(ctx, chat)
      ..currentUser = me()
      ..isBroadcast = false
      ..messages = messages ?? row(ctx, chat).messages!.values.toList();
  }

  IsmChatMessageModel unsent(int chat, String body, {int sentAt = 3000000}) =>
      message(
        body: body,
        sentAt: sentAt,
        messageId: '',
        conversationId: chatId(chat),
      );

  /// Every preview [chat] shows on screen from now on.
  List<String?> recordPreviews(ChatTestContext ctx, int chat) {
    final shown = <String?>[];
    final worker = ever<List<IsmChatConversationModel>>(
      ctx.conversations.conversations
          as RxInterface<List<IsmChatConversationModel>>,
      (_) {
        final body = preview(ctx, chat);
        if (shown.isEmpty || shown.last != body) shown.add(body);
      },
    );
    addTearDown(worker.dispose);
    return shown;
  }

  void defaults(FakeChatApi api) => api.registerSendDefaults();

  chatTestWidgets('back press updates the row before anything is awaited',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      openChat(ctx, 2, messages: [unsent(2, 'just sent')]);

      final done = ctx.page.updateLastMessage();
      expect(preview(ctx, 2), 'just sent');
      expect(
        ctx.conversations.conversations.first.conversationId,
        chatId(2),
        reason: 'the newest chat moves to the top',
      );

      await done;
      expect(preview(ctx, 2), 'just sent');
      final stored = await ctx.db!.getConversation(chatId(2));
      expect(stored?.lastMessageDetails?.body, 'just sent');
    });
  }, setUpApi: defaults);

  chatTestWidgets('back press keeps a server id the chat has not loaded yet',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      await ctx.conversations.updateConversationRow(
        conversationId: chatId(1),
        save: (stored) => stored?.copyWith(
          lastMessageDetails: stored.lastMessageDetails?.copyWith(
            body: 'confirmed',
            messageId: 'server-id',
            sentAt: 3000000,
          ),
        ),
      );
      openChat(ctx, 1, messages: [unsent(1, 'confirmed')]);
      await ctx.page.updateLastMessage();
      expect(row(ctx, 1).lastMessageDetails?.messageId, 'server-id');
    });
  }, setUpApi: defaults);

  chatTestWidgets('opening another chat during back press is safe',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      openChat(ctx, 1, messages: [unsent(1, 'for chat 1')]);
      final done = ctx.page.updateLastMessage();
      openChat(ctx, 2, messages: [unsent(2, 'for chat 2')]);
      await done;

      final first = await ctx.db!.getConversation(chatId(1));
      final second = await ctx.db!.getConversation(chatId(2));
      expect(first?.lastMessageDetails?.body, 'for chat 1');
      expect(second?.lastMessageDetails?.body, 'old 2');
      expect(
        IsmChatUtility.chatPageControllerRegistered,
        isTrue,
        reason: 'the newly opened chat still uses this controller',
      );
      expect(ctx.page.isClosed, isFalse);
    });
  }, setUpApi: defaults);

  chatTestWidgets('leaving a chat still removes its controller',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      openChat(ctx, 1);
      await ctx.page.updateLastMessage();
      expect(IsmChatUtility.chatPageControllerRegistered, isFalse);
    });
  }, setUpApi: defaults);

  chatTestWidgets('a sent message shows before anything is awaited',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      ctx.page.updateLastMessagOnCurrentTime(unsent(2, 'single'));
      expect(preview(ctx, 2), 'single');

      // In a batch every row shows, but only the last one is saved.
      ctx.page.updateLastMessagOnCurrentTime(unsent(3, 'one'), save: false);
      expect(preview(ctx, 3), 'one');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      var stored = await ctx.db!.getConversation(chatId(3));
      expect(stored?.lastMessageDetails?.body, 'old 3');

      ctx.page.updateLastMessagOnCurrentTime(unsent(3, 'two'));
      expect(preview(ctx, 3), 'two');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      stored = await ctx.db!.getConversation(chatId(3));
      expect(stored?.lastMessageDetails?.body, 'two');
    });
  }, setUpApi: defaults);

  chatTestWidgets('a sent text shows and is saved before the server answers',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      openChat(ctx, 3);
      ctx.page
        ..didReactedLast = true
        ..chatInputController.text = 'hello there'
        ..sendTextMessage(conversationId: chatId(3), userId: kOpponentId);

      await until(() => preview(ctx, 3) == 'hello there');
      expect(row(ctx, 3).lastMessageDetails?.messageId, isEmpty);
      expect(ctx.page.didReactedLast, isFalse);
      var saved = false;
      while (!saved) {
        final stored = await ctx.db!.getConversation(chatId(3));
        saved = stored?.lastMessageDetails?.body == 'hello there';
      }
      expect(row(ctx, 3).lastMessageDetails?.messageId, isEmpty);

      // The server id reaches the list without a reload.
      await until(
        () => row(ctx, 3).lastMessageDetails?.messageId == 'server-msg',
      );
      expect(preview(ctx, 3), 'hello there');

      // The send ends by reloading the open chat; let it finish before the
      // controllers are removed.
      await until(
        () => ctx.page.messages.any((m) => m.messageId == 'server-msg'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
  }, setUpApi: (api) {
    api
      ..registerSendDefaults()
      ..onDynamic(
        'POST',
        '/chat/message',
        (_) => FakeResponse.json(
          {'messageId': 'server-msg'},
          delay: const Duration(milliseconds: 600),
        ),
      );
  });

  for (final rejected in [false, true]) {
    chatTestWidgets(
        'a late ${rejected ? 'failure' : 'confirmation'} keeps the newer '
        'preview', (tester, ctx) async {
      await tester.runAsync(() async {
        await seed(ctx);
        final older = unsent(1, 'first', sentAt: 3000000);
        final newer = unsent(1, 'second', sentAt: 3000001);
        for (final sent in [older, newer]) {
          await ctx.db!.saveMessage(sent, IsmChatDbBox.pending);
          ctx.page.updateLastMessagOnCurrentTime(sent);
        }
        await until(() => preview(ctx, 1) == 'second');
        final shown = recordPreviews(ctx, 1);

        await ctx.common.sendMessage(
          showInConversation: true,
          messageType: 0,
          encrypted: false,
          deviceId: 'device-1',
          conversationId: chatId(1),
          body: older.body,
          createdAt: older.sentAt,
          notificationBody: '',
          notificationTitle: '',
          customType: IsmChatCustomMessageType.text.value,
        );
        await ctx.conversations.getConversationsFromDB();

        expect(preview(ctx, 1), 'second');
        expect(row(ctx, 1).lastMessageDetails?.messageId, isEmpty);
        expect(shown, isNot(contains('first')));
        final stored = await ctx.db!.getConversation(chatId(1));
        expect(stored?.messages?['${older.sentAt}']?.body, 'first');
      });
    }, setUpApi: (api) {
      api.registerSendDefaults();
      if (rejected) {
        api.on(
          'POST',
          '/chat/message',
          FakeResponse.json({'error': 'rejected'}, status: 422),
        );
      }
    });
  }

  chatTestWidgets('slow delivered requests do not delay other chats',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx, chats: 6);
      final watch = Stopwatch()..start();
      for (var i = 0; i < 6; i++) {
        await receive(i, 'new-$i', sentAt: 2000000 + i);
      }
      await until(
        () => [0, 1, 2, 3, 4, 5].every(
          (i) =>
              preview(ctx, i) == 'new-$i' &&
              row(ctx, i).unreadMessagesCount == 1,
        ),
      );
      // One request alone takes 2 s; waiting for each would take 10 s.
      expect(watch.elapsedMilliseconds, lessThan(2000));
      expect(
        ctx.api.requestsTo('/indicator/delivered').length,
        lessThanOrEqualTo(4),
      );

      await until(
        () => ctx.api.requestsTo('/indicator/delivered').length == 6,
      );
    });
  }, setUpApi: (api) {
    api
      ..registerSendDefaults()
      ..on(
        'PUT',
        '/indicator/delivered',
        const FakeResponse('{}', delay: Duration(seconds: 2)),
      );
  });

  chatTestWidgets('an open chat reports delivered, then read, per message',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      openChat(ctx, 0);
      await receive(0, 'm1', sentAt: 2000001);
      await receive(0, 'm2', sentAt: 2000002);
      await until(() => ctx.api.requestsTo('/indicator/read').length == 2);
      final order = [
        for (final request in ctx.api.requests)
          if (request.url.path.endsWith('/indicator/delivered') ||
              request.url.path.endsWith('/indicator/read'))
            '${request.url.pathSegments.last} ${request.json['messageId']}',
      ];
      expect(order, ['delivered m1', 'read m1', 'delivered m2', 'read m2']);
      // Let the open chat's own reload finish.
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
  }, setUpApi: defaults);

  chatTestWidgets('logout drops requests that have not been sent',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      openChat(ctx, 0);
      await receive(0, 'm1', sentAt: 2000001);
      await receive(0, 'm2', sentAt: 2000002);
      await until(() => preview(ctx, 0) == 'm2');
      await Get.delete<IsmChatMqttController>(force: true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(ctx.api.requestsTo('/indicator/delivered'), hasLength(1));
      expect(ctx.api.requestsTo('/indicator/read'), isEmpty);
    });
  }, setUpApi: (api) {
    api
      ..registerSendDefaults()
      ..on(
        'PUT',
        '/indicator/delivered',
        const FakeResponse('{}', delay: Duration(milliseconds: 400)),
      );
  });

  chatTestWidgets('a burst asks for the total unread count at most twice',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final mqtt = Get.find<IsmChatMqttController>();
      int requests() => ctx.api.requestsTo('includeConversationStatus').length;
      final before = requests();
      for (var i = 0; i < 10; i++) {
        mqtt.handleUnreadMessages(kOpponentId);
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(requests() - before, 2);

      mqtt.handleUnreadMessages(kOpponentId);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(requests() - before, 3);
    });
  }, setUpApi: defaults);

  /// Changes [conversation] to show "newer" with one unread message.
  IsmChatConversationModel newer(IsmChatConversationModel conversation) =>
      conversation.copyWith(
        unreadMessagesCount: 1,
        lastMessageDetails: conversation.lastMessageDetails?.copyWith(
          customType: IsmChatCustomMessageType.text,
          body: 'newer',
          messageId: '',
          sentAt: 5000000,
        ),
      );

  /// Gives [chat] a preview that every reload rebuilds and saves.
  Future<void> needsRepair(ChatTestContext ctx, int chat) async {
    await ctx.db!.updateConversation(
      conversationId: chatId(chat),
      update: (stored) => stored?.copyWith(
        lastMessageDetails: stored.lastMessageDetails?.copyWith(
          customType: IsmChatCustomMessageType.conversationCreated,
        ),
      ),
    );
  }

  /// Makes later saves of [chat] wait for [gate], then saves [change].
  Future<void> holdSaves(
    ChatTestContext ctx,
    int chat,
    Completer<void> gate, {
    IsmChatConversationModel Function(IsmChatConversationModel)? change,
  }) async {
    await ctx.db!.updateConversation(
      conversationId: chatId(chat),
      update: (stored) async {
        await gate.future;
        return stored == null ? null : change?.call(stored);
      },
    );
  }

  /// Long enough for a small reload to read everything and reach a held save.
  Future<void> reloadToWait() =>
      Future<void>.delayed(const Duration(milliseconds: 300));

  chatTestWidgets('a reload keeps a row that is still being saved',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      final gate = Completer<void>();
      final held = holdSaves(ctx, 2, gate);
      final save = ctx.conversations.updateConversationRow(
        conversationId: chatId(2),
        show: newer,
        save: (stored) => stored == null ? null : newer(stored),
      );

      // The database still has the old row.
      await ctx.conversations.getConversationsFromDB();
      expect(preview(ctx, 2), 'newer');
      expect(row(ctx, 2).unreadMessagesCount, 1);
      expect(
        ctx.conversations.conversations.first.conversationId,
        chatId(2),
      );

      gate.complete();
      await held;
      await save;
      await ctx.conversations.getConversationsFromDB();
      expect(preview(ctx, 2), 'newer');
      expect(row(ctx, 2).unreadMessagesCount, 1);
    });
  }, setUpApi: defaults);

  chatTestWidgets('a reload keeps a row saved after it read the database',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      await needsRepair(ctx, 0);
      final gate = Completer<void>();
      final held = holdSaves(ctx, 0, gate);
      // Reads every row, then waits to save the repair of chat 0.
      final reload = ctx.conversations.getConversationsFromDB();
      await reloadToWait();

      await ctx.conversations.updateConversationRow(
        conversationId: chatId(2),
        show: newer,
        save: (stored) => stored == null ? null : newer(stored),
      );
      final shown = recordPreviews(ctx, 2);
      gate.complete();
      await held;
      await reload;
      expect(shown, ['newer']);
      expect(row(ctx, 2).unreadMessagesCount, 1);
    });
  }, setUpApi: defaults);

  chatTestWidgets('repairing a preview never undoes a newer saved one',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      await needsRepair(ctx, 1);
      final gate = Completer<void>();
      final held = holdSaves(ctx, 1, gate, change: newer);
      // Reads the old preview; its repair waits behind the newer save.
      final reload = ctx.conversations.getConversationsFromDB();
      await reloadToWait();

      gate.complete();
      await held;
      await reload;
      final stored = await ctx.db!.getConversation(chatId(1));
      expect(stored?.lastMessageDetails?.body, 'newer');
    });
  }, setUpApi: defaults);

  chatTestWidgets('overlapping saves never show the older one again',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      final shown = recordPreviews(ctx, 1);
      Future<void> update(String body, int sentAt) {
        IsmChatConversationModel change(IsmChatConversationModel c) =>
            c.copyWith(
              lastMessageDetails: c.lastMessageDetails
                  ?.copyWith(body: body, messageId: '', sentAt: sentAt),
            );
        return ctx.conversations.updateConversationRow(
          conversationId: chatId(1),
          show: change,
          save: (stored) => stored == null ? null : change(stored),
        );
      }

      await Future.wait([
        update('a', 4000001),
        update('b', 4000002),
        update('c', 4000003),
      ]);
      expect(shown, ['a', 'b', 'c']);
      final stored = await ctx.db!.getConversation(chatId(1));
      expect(stored?.lastMessageDetails?.body, 'c');
    });
  }, setUpApi: defaults);

  chatTestWidgets('a change that was not saved is put back',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      IsmChatConversationModel change(IsmChatConversationModel c) =>
          c.copyWith(unreadMessagesCount: 9);

      await ctx.conversations.updateConversationRow(
        conversationId: chatId(1),
        show: change,
        save: (_) => null,
      );
      await until(() => row(ctx, 1).unreadMessagesCount == 0);

      await expectLater(
        ctx.conversations.updateConversationRow(
          conversationId: chatId(1),
          show: change,
          save: (_) => throw StateError('save failed'),
        ),
        throwsStateError,
      );
      await until(() => row(ctx, 1).unreadMessagesCount == 0);
    });
  }, setUpApi: defaults);

  chatTestWidgets('a row update keeps the search filter', (tester, ctx) async {
    await tester.runAsync(() async {
      await seed(ctx);
      ctx.conversations.conversations = [row(ctx, 1), row(ctx, 2)];
      IsmChatConversationModel change(IsmChatConversationModel c) =>
          c.copyWith(unreadMessagesCount: 4);

      for (final chat in [0, 2]) {
        await ctx.conversations.updateConversationRow(
          conversationId: chatId(chat),
          show: change,
          save: (stored) => stored == null ? null : change(stored),
        );
      }
      expect(
        ctx.conversations.conversations.map((c) => c.conversationId),
        [chatId(1), chatId(2)],
      );
      expect(row(ctx, 2).unreadMessagesCount, 4);
      final hidden = await ctx.db!.getConversation(chatId(0));
      expect(hidden?.unreadMessagesCount, 4);
    });
  }, setUpApi: defaults);

  chatTestWidgets('rows that share a time keep their order',
      (tester, ctx) async {
    final rows = [
      for (var i = 0; i < 60; i++)
        directConversation(conversationId: chatId(i)),
    ];
    expect(
      ctx.conversations.orderConversations(rows).map((c) => c.conversationId),
      rows.map((c) => c.conversationId),
    );
  });
}
