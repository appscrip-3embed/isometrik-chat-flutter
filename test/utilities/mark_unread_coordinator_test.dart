import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// "Mark as unread": who sees it, what the API gets, and that nothing marks
/// the chat read again before it is reopened.
void main() {
  late IsmChatPageProperties saved;

  setUp(() {
    saved = IsmChatProperties.chatPageProperties;
    IsmChatMarkUnreadCoordinator.reset();
  });
  tearDown(() {
    IsmChatProperties.chatPageProperties = saved;
    IsmChatMarkUnreadCoordinator.reset();
  });

  void enable() =>
      IsmChatProperties.chatPageProperties = IsmChatPageProperties(
        features: [
          ...ismChatDefaultPageFeatures,
          IsmChatFeature.markMessageUnread,
        ],
      );

  const unreadPath = '/chat/messages/unread';
  const readPath = '/chat/messages/read';
  void defaults(FakeChatApi api) => api
    ..registerSendDefaults()
    ..on('PUT', unreadPath, FakeResponse.json({'msg': 'ok'}))
    ..on('PUT', readPath, FakeResponse.json({'msg': 'ok'}));

  final rows = [
    message(sentAt: 1000, body: 'a', messageId: 'm1', sentByMe: false),
    message(sentAt: 1100, body: 'b', messageId: 'm2'),
    message(sentAt: 1200, body: 'c', messageId: 'm3', sentByMe: false),
  ];

  Future<void> open(ChatTestContext ctx) async {
    enable();
    final conv = directConversation(
      messages: {for (final m in rows) '${m.sentAt}': m},
    ).copyWith(
      unreadMessagesCount: 0,
      lastMessageDetails: LastMessageDetails(
        showInConversation: true,
        sentAt: 1200,
        senderName: kOpponentName,
        messageType: 0,
        messageId: 'm3',
        conversationId: kDirectConversationId,
        body: 'c',
        sentByMe: false,
        customType: IsmChatCustomMessageType.text,
        reactionType: '',
      ),
    );
    await ctx.db!.saveConversation(conversation: conv);
    await ctx.conversations.getConversationsFromDB();
    ctx.page
      ..conversation = conv
      ..currentUser = me()
      ..isBroadcast = false
      ..messages = [...rows];
  }

  Future<bool> mark(String id) => IsmChat.i.markMessageUnread(
    conversationId: kDirectConversationId,
    messageId: id,
  );
  Future<IsmChatConversationModel?> stored(ChatTestContext ctx) =>
      ctx.db!.getConversation(kDirectConversationId);

  group('menu', () {
    bool shown(IsmChatMessageModel m) =>
        m.focusMenuList.contains(IsmChatFocusMenuType.markUnread);

    test('opt-in, for own and received messages', () {
      expect(
        ismChatDefaultPageFeatures,
        isNot(contains(IsmChatFeature.markMessageUnread)),
      );
      IsmChatProperties.chatPageProperties = IsmChatPageProperties();
      expect(rows.any(shown), isFalse);
      enable();
      expect(rows.every(shown), isTrue);
    });

    test('every message kind has it, sent and received', () {
      enable();
      for (final type in [
        IsmChatCustomMessageType.text,
        IsmChatCustomMessageType.link,
        IsmChatCustomMessageType.reply,
        IsmChatCustomMessageType.forward,
        IsmChatCustomMessageType.image,
        IsmChatCustomMessageType.video,
        IsmChatCustomMessageType.audio,
        IsmChatCustomMessageType.file,
        IsmChatCustomMessageType.location,
        IsmChatCustomMessageType.contact,
      ]) {
        for (final sentByMe in [true, false]) {
          expect(
            shown(message(customType: type, sentByMe: sentByMe)),
            isTrue,
            reason: '${type.name}, sentByMe: $sentByMe',
          );
        }
      }
    });

    test('hidden for unsent, deleted and status rows', () {
      enable();
      expect(shown(message(messageId: '')), isFalse);
      for (final type in [
        IsmChatCustomMessageType.deletedForEveryone,
        IsmChatCustomMessageType.addMember,
        IsmChatCustomMessageType.date,
      ]) {
        expect(shown(message(customType: type)), isFalse, reason: type.name);
      }
    });
  });

  test('the marked message survives storage and clears with an empty id', () {
    final conv = directConversation().copyWith(markedUnreadMessageId: 'm2');
    final decoded = IsmChatConversationModel.fromMap(conv.toMap());
    expect(decoded.markedUnreadMessageId, 'm2');
    expect(decoded.copyWith().markedUnreadMessageId, 'm2');
    expect(
      decoded.copyWith(markedUnreadMessageId: '').markedUnreadMessageId,
      isNull,
    );
  });

  chatTestWidgets('marks, keeps the badge after back press, sends no read', (
    tester,
    ctx,
  ) async {
    await tester.runAsync(() async {
      await open(ctx);
      expect(await mark('m2'), isTrue);
      final request = ctx.api.requestsTo(unreadPath, method: 'PUT').single;
      expect(request.json, {
        'conversationId': kDirectConversationId,
        'messageId': 'm2',
      });
      expect(ctx.conversations.conversations.single.unreadMessagesCount, 2);

      // App resume, an incoming message and leaving the chat.
      await ctx.page.readAllMessages();
      await ctx.page.updateUnreadMessgaeCount();
      await ctx.page.updateLastMessage();

      expect(ctx.api.requestsTo(readPath, method: 'PUT'), isEmpty);
      final row = await stored(ctx);
      expect(row?.unreadMessagesCount, 2);
      expect(row?.markedUnreadMessageId, 'm2');
      expect(row?.messages?.length, rows.length);
    });
  }, setUpApi: defaults);

  chatTestWidgets('a list sync takes the server count and keeps the mark', (
    tester,
    ctx,
  ) async {
    await tester.runAsync(() async {
      await open(ctx);
      await mark('m2');
      await ctx.db!.createAndUpdateConversation(
        directConversation().copyWith(unreadMessagesCount: 1),
      );
      final row = await stored(ctx);
      expect(row?.unreadMessagesCount, 1);
      expect(row?.markedUnreadMessageId, 'm2');
    });
  }, setUpApi: defaults);

  chatTestWidgets('sending a message reads the chat again', (
    tester,
    ctx,
  ) async {
    await tester.runAsync(() async {
      await open(ctx);
      await mark('m2');
      ctx.page.addLocalOutgoingRow(message(sentAt: 5000, messageId: ''));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(ctx.api.requestsTo(readPath, method: 'PUT'), hasLength(1));
      final row = await stored(ctx);
      expect(row?.unreadMessagesCount, 0);
      expect(row?.markedUnreadMessageId, isNull);
    });
  }, setUpApi: defaults);

  chatTestWidgets('a refused request changes nothing', (tester, ctx) async {
    await tester.runAsync(() async {
      await open(ctx);
      expect(await mark('m2'), isFalse);
      expect((await stored(ctx))?.markedUnreadMessageId, isNull);
      expect(
        IsmChatMarkUnreadCoordinator.isReadPaused(kDirectConversationId),
        isFalse,
      );
    });
  }, setUpApi: (api) {
    defaults(api);
    api.on('PUT', unreadPath, FakeResponse.json({'error': 'no'}, status: 400));
  });

  chatTestWidgets('waits for a read already on its way', (tester, ctx) async {
    await tester.runAsync(() async {
      await open(ctx);
      final read = Completer<void>();
      final reading = IsmChatMarkUnreadCoordinator.read(
        kDirectConversationId,
        () => read.future,
      );
      final marking = mark('m2');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(ctx.api.requestsTo(unreadPath, method: 'PUT'), isEmpty);
      read.complete();
      await reading;
      expect(await marking, isTrue);
    });
  }, setUpApi: defaults);
}
