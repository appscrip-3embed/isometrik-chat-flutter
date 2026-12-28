import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// The "N unread messages" divider: which row it sits above, when it waits,
/// and when it goes away.
void main() {
  IsmChatMessageModel incoming(int n) => message(
    sentAt: 1000 + n * 100,
    body: 'incoming $n',
    messageId: 'in-$n',
    sentByMe: false,
  );

  /// Opens the direct chat with [unread] unread messages, the newest of them
  /// [newestId]. [stored] is what the local DB holds; [server] what the
  /// messages API returns.
  Future<void> openChat(
    WidgetTester tester,
    ChatTestContext ctx, {
    required int unread,
    required String newestId,
    required List<IsmChatMessageModel> stored,
    List<IsmChatMessageModel> server = const [],
    String? markedId,
  }) async {
    final conv = directConversation().copyWith(
      unreadMessagesCount: unread,
      markedUnreadMessageId: markedId,
      lastMessageDetails: LastMessageDetails(
        showInConversation: true,
        sentAt: 9000,
        senderName: kOpponentName,
        senderId: kOpponentId,
        messageType: 0,
        messageId: newestId,
        conversationId: kDirectConversationId,
        body: 'newest',
        sentByMe: false,
      ),
    );
    await tester.runAsync(() async {
      await ctx.db!.saveConversation(conversation: conv);
      for (final m in stored) {
        await ctx.db!.saveMessage(m);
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
          for (final m in server)
            messageJson(
              messageId: m.messageId!,
              body: m.body,
              sentAt: m.sentAt,
              senderId: m.sentByMe ? kMeId : kOpponentId,
            ),
        ],
      }),
    );
    await pumpSdkScreen(tester, child: const IsmChatPageView());
    await pumpUntil(tester, () => !ctx.page.isMessagesLoading);
    await settle(tester);
  }

  Finder dividerAbove(IsmChatMessageModel row) => find.descendant(
    of: find.byKey(ValueKey(row.listWidgetKey)),
    matching: find.byType(IsmChatUnreadDivider),
  );

  final mine = message(sentAt: 900, body: 'mine', messageId: 'mine-1');

  chatTestWidgets('sits above the first unread message, mine not counted', (
    tester,
    ctx,
  ) async {
    final stored = [mine, incoming(1), incoming(2), incoming(3)];
    await openChat(tester, ctx, unread: 2, newestId: 'in-3', stored: stored);

    expect(find.byType(IsmChatUnreadDivider), findsOneWidget);
    expect(dividerAbove(incoming(2)), findsOneWidget);
    expect(find.text(IsmChatStrings.unreadMessagesLabel(2)), findsOneWidget);
    expect(ctx.page.unreadAtOpen, 2);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('waits until the newest unread message is loaded', (
    tester,
    ctx,
  ) async {
    // The DB is behind: in-3 only comes with the server fetch. Placing it
    // on the first read would count in-1 and in-2 and sit one row too high.
    await openChat(
      tester,
      ctx,
      unread: 2,
      newestId: 'in-3',
      stored: [mine, incoming(1), incoming(2)],
      server: [mine, incoming(1), incoming(2), incoming(3)],
    );
    await pumpUntil(
      tester,
      () => ctx.page.messages.any((m) => m.messageId == 'in-3'),
    );
    await settle(tester);

    expect(find.byType(IsmChatUnreadDivider), findsOneWidget);
    expect(dividerAbove(incoming(2)), findsOneWidget);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('waits for the sync when only the newest arrived live', (
    tester,
    ctx,
  ) async {
    // Back online: in-5 came over MQTT, but in-3 and in-4 were missed and
    // only come with the open sync. Placing it on the first read would count
    // in-5, in-2 and in-1 and sit above in-1, which was already read.
    await openChat(
      tester,
      ctx,
      unread: 3,
      newestId: 'in-5',
      stored: [mine, incoming(1), incoming(2), incoming(5)],
      server: [mine, for (var n = 1; n <= 5; n++) incoming(n)],
    );
    await pumpUntil(
      tester,
      () => ctx.page.messages.any((m) => m.messageId == 'in-3'),
    );
    await settle(tester);

    expect(find.byType(IsmChatUnreadDivider), findsOneWidget);
    expect(dividerAbove(incoming(3)), findsOneWidget);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a read chat shows none', (tester, ctx) async {
    await openChat(
      tester,
      ctx,
      unread: 0,
      newestId: 'in-2',
      stored: [mine, incoming(1), incoming(2)],
    );
    expect(find.byType(IsmChatUnreadDivider), findsNothing);
    expect(ctx.page.unreadDividerKey, isNull);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('sending a message clears it', (tester, ctx) async {
    await openChat(
      tester,
      ctx,
      unread: 1,
      newestId: 'in-2',
      stored: [mine, incoming(1), incoming(2)],
    );
    expect(dividerAbove(incoming(2)), findsOneWidget);

    ctx.page
      ..addLocalOutgoingRow(message(sentAt: 5000, body: 'reply', messageId: ''))
      ..update();
    await settle(tester);

    expect(find.byType(IsmChatUnreadDivider), findsNothing);
    expect(ctx.page.unreadDividerKey, isNull);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('sits above an own message marked as unread', (
    tester,
    ctx,
  ) async {
    final own = message(sentAt: 1150, body: 'own', messageId: 'own-1');
    await openChat(
      tester,
      ctx,
      // What the server may say when only own messages are left out.
      unread: 0,
      newestId: 'in-2',
      stored: [mine, incoming(1), own, incoming(2)],
      markedId: 'own-1',
    );
    expect(dividerAbove(own), findsOneWidget);
    expect(find.text(IsmChatStrings.unreadMessagesLabel(2)), findsOneWidget);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a long unread run scrolls up to it', (tester, ctx) async {
    final stored = [mine, for (var n = 1; n <= 40; n++) incoming(n)];
    await openChat(tester, ctx, unread: 30, newestId: 'in-40', stored: stored);
    await settle(tester);

    expect(dividerAbove(incoming(11)), findsOneWidget);
    // Rows are built lazily: the divider exists only if it was brought on
    // screen, which also leaves the newest message out of view.
    expect(find.text(IsmChatStrings.unreadMessagesLabel(30)), findsOneWidget);
    expect(find.text('incoming 40'), findsNothing);
  }, setUpApi: (api) => api.registerSendDefaults());

  testWidgets('label reads singular and plural', (tester) async {
    expect(IsmChatStrings.unreadMessagesLabel(1), '1 unread message');
    expect(IsmChatStrings.unreadMessagesLabel(4), '4 unread messages');
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: IsmChatUnreadDivider(count: 4))),
    );
    expect(find.text('4 unread messages'), findsOneWidget);
    expect(find.bySemanticsLabel('4 unread messages'), findsOneWidget);
  });
}
