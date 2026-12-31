import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_bootstrap.dart';

/// The signed-in user leaves the open group on another device (e.g. web).
void main() {
  Future<void> open(WidgetTester tester, ChatTestContext ctx) async {
    await tester.runAsync(
      () => ctx.db!.saveConversation(conversation: groupConversation()),
    );
    ctx.conversations.conversations = [groupConversation()];
    ctx.page.conversation = groupConversation();
  }

  void serverSays(ChatTestContext ctx, {required bool left}) => ctx.api.on(
        'GET',
        '/chat/conversation/details',
        FakeResponse.json({
          'conversationDetails': {
            'conversationId': kGroupConversationId,
            'conversationTitle': 'G',
            'isGroup': true,
            'conversationType': 1,
            'usersOwnDetails': {
              'memberId': kMeId,
              'isAdmin': false,
              'isDeleted': false,
              'hasLeft': left,
            },
            'leftMembers': left ? [kMeId] : <String>[],
          },
        }),
      );

  const leaveRow = {
    'action': 'memberLeave',
    'conversationId': kGroupConversationId,
    'conversationStatusMessage': true,
    'messageId': 'leave-1',
    'sentAt': 1798721969623,
    'userId': kMeId,
    'userName': kMeName,
  };

  int notices(ChatTestContext ctx) => ctx.page.messages
      .where((m) => m.customType == IsmChatCustomMessageType.memberLeave)
      .length;

  chatTestWidgets('a live event shows the notice and locks the composer',
      (tester, ctx) async {
    final mqtt = Get.put(
      IsmChatMqttController(
        IsmChatMqttViewModel(
          IsmChatMqttRepository(apiWrapper: ctx.api.wrapper()),
        ),
      ),
    )..userConfig = IsmChatConfig.communicationConfig.userConfig;
    await open(tester, ctx);
    serverSays(ctx, left: true);
    mqtt.onMqttEvent(event: EventModel(topic: 'act', payload: leaveRow));
    await tester.pump(const Duration(milliseconds: 100));
    await settle(tester, rounds: 10);
    expect(notices(ctx), 1);
    expect(ctx.page.isActionAllowed, isTrue);
    expect(ctx.page.conversation!.isCurrentUserOutOfGroup, isTrue);
    await tester.pump(const Duration(seconds: 6));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('without an event, a details refresh does the same, once',
      (tester, ctx) async {
    await open(tester, ctx);
    serverSays(ctx, left: true);
    ctx.api.on('GET', '/chat/messages', FakeResponse.json({
      'messages': [leaveRow],
    }));
    await tester.runAsync(ctx.page.getConverstaionDetails);
    await settle(tester, rounds: 10);
    expect(ctx.page.isActionAllowed, isTrue);
    expect(ctx.page.conversation!.isCurrentUserOutOfGroup, isTrue);
    expect(notices(ctx), 1);

    final fetches = ctx.api.requestsTo('/chat/messages').length;
    await tester.runAsync(ctx.page.getConverstaionDetails);
    await settle(tester, rounds: 10);
    expect(ctx.api.requestsTo('/chat/messages').length, fetches);
    expect(notices(ctx), 1);
    await tester.pump(const Duration(seconds: 6));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a reply requested before the leave does not undo it',
      (tester, ctx) async {
    await open(tester, ctx);
    serverSays(ctx, left: false);
    await tester.runAsync(() async {
      final request = ctx.page.getConverstaionDetails();
      ctx.page.conversation = ctx.page.conversation!.withLeftMembers([kMeId]);
      await request;
    });
    expect(ctx.page.isActionAllowed, isTrue);
    expect(ctx.page.conversation!.isCurrentUserOutOfGroup, isTrue);
    await tester.pump(const Duration(seconds: 6));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a reply requested before a rejoin does not undo it',
      (tester, ctx) async {
    await open(tester, ctx);
    ctx.page.conversation = ctx.page.conversation!.withLeftMembers([kMeId]);
    serverSays(ctx, left: true);
    await tester.runAsync(() async {
      final request = ctx.page.getConverstaionDetails();
      ctx.page.conversation =
          ctx.page.conversation!.withoutLeftMembers([kMeId]);
      await request;
    });
    expect(ctx.page.isActionAllowed, isFalse);
    expect(ctx.page.conversation!.isCurrentUserOutOfGroup, isFalse);
    await tester.pump(const Duration(seconds: 6));
  }, setUpApi: (api) => api.registerSendDefaults());
}
