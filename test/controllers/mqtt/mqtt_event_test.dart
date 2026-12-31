import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_bootstrap.dart';

void main() {
  chatTestWidgets('incoming chatMessageSent is queued onto the open chat',
      (tester, ctx) async {
    await tester.runAsync(
      () => ctx.db!.saveConversation(conversation: directConversation()),
    );
    ctx.page.conversation = directConversation();
    ctx.page.currentUser = me();

    final mqtt = Get.put(
      IsmChatMqttController(
        IsmChatMqttViewModel(IsmChatMqttRepository(apiWrapper: ctx.api.wrapper())),
      ),
    );

    mqtt.onMqttEvent(
      event: EventModel(
        topic: 'msg',
        payload: {
          ...messageJson(
            messageId: 'live-1',
            body: 'from mqtt',
            senderId: kOpponentId,
          ),
          'action': 'chatMessageSent',
        },
      ),
    );
    await pumpUntil(
      tester,
      () => ctx.page.messages.any((m) => m.messageId == 'live-1'),
    );
    expect(ctx.page.messages.any((m) => m.body == 'from mqtt'), isTrue);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('typing and read actions are accepted without throwing',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    final mqtt = Get.put(
      IsmChatMqttController(
        IsmChatMqttViewModel(IsmChatMqttRepository(apiWrapper: ctx.api.wrapper())),
      ),
    );
    mqtt.onMqttEvent(
      event: EventModel(
        topic: 'act',
        payload: {
          'action': IsmChatActionEvents.typingEvent.name,
          'conversationId': kDirectConversationId,
          'userId': kOpponentId,
          'userName': kOpponentName,
          'sentAt': 1,
        },
      ),
    );
    mqtt.onMqttEvent(
      event: EventModel(
        topic: 'act',
        payload: {
          'action': IsmChatActionEvents.messageRead.name,
          'conversationId': kDirectConversationId,
          'messageId': 'm1',
          'userId': kOpponentId,
          'sentAt': 2,
        },
      ),
    );
    mqtt.onMqttEvent(
      event: EventModel(
        topic: 'act',
        payload: {
          'action': 'membersAdd',
          'conversationId': kGroupConversationId,
          'memberId': 'user-new',
          'memberName': 'New',
          'sentAt': 3,
        },
      ),
    );
    mqtt.onMqttEvent(
      event: EventModel(
        topic: 'act',
        payload: {
          'action': IsmChatActionEvents.meetingCreated.name,
          'conversationId': kDirectConversationId,
          'meetingId': 'meet-1',
          'sentAt': 4,
        },
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(mqtt, isNotNull);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a live removal marks me as left, adding me back clears it',
      (tester, ctx) async {
    await tester.runAsync(
      // I am outside the loaded members page.
      () => ctx.db!.saveConversation(
        conversation: groupConversation().copyWith(members: [user()]),
      ),
    );
    final mqtt = Get.put(
      IsmChatMqttController(
        IsmChatMqttViewModel(IsmChatMqttRepository(apiWrapper: ctx.api.wrapper())),
      ),
    );

    Future<bool> leftAfter(String action, int sentAt) async {
      mqtt.onMqttEvent(
        event: EventModel(
          topic: 'act',
          payload: {
            'action': action,
            'conversationId': kGroupConversationId,
            'userId': kOpponentId,
            'userName': kOpponentName,
            'members': [
              {'memberId': kMeId, 'memberName': kMeName},
            ],
            'sentAt': sentAt,
          },
        ),
      );
      late IsmChatConversationModel saved;
      await tester.runAsync(() async {
        for (var i = 0; i < 100; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          saved = (await ctx.db!.getConversation(kGroupConversationId))!;
          if (saved.lastMessageDetails?.sentAt == sentAt) break;
        }
      });
      expect(saved.lastMessageDetails?.sentAt, sentAt);
      return saved.hasCurrentUserLeftGroup;
    }

    expect(await leftAfter('membersRemove', 1000), isTrue);
    expect(await leftAfter('membersAdd', 2000), isFalse);
  });

  for (final own in [true, false]) {
    chatTestWidgets(
        'a live group type change by ${own ? 'me on web' : 'another admin'} '
        'updates the open chat, list and DB', (tester, ctx) async {
      final group = groupConversation().copyWith(
        conversationType: IsmChatConversationType.public,
      );
      await tester.runAsync(
        () => ctx.db!.saveConversation(conversation: group),
      );
      ctx.page.conversation = group;
      IsmChatUtility.conversationController.conversations = [group];
      final mqtt = Get.put(
        IsmChatMqttController(
          IsmChatMqttViewModel(
            IsmChatMqttRepository(apiWrapper: ctx.api.wrapper()),
          ),
        ),
      )..userConfig = IsmChatConfig.communicationConfig.userConfig;

      final event = EventModel(
        topic: 'act',
        payload: {
          'action': 'conversationTypeUpdated',
          'conversationId': kGroupConversationId,
          'conversationStatusMessage': true,
          'conversationType': 0,
          'previousConversationType': 1,
          'messageId': 'type-1',
          'privateOneToOne': false,
          'senderInfo': {'lastSeen': 1786775965911, 'online': false},
          'sentAt': 1798721969623,
          'userId': own ? kMeId : kOpponentId,
          'userName': own ? kMeName : kOpponentName,
        },
      );
      // Delivered twice: still one notice.
      mqtt
        ..onMqttEvent(event: event)
        ..onMqttEvent(event: event);
      bool isNotice(IsmChatMessageModel m) =>
          m.customType == IsmChatCustomMessageType.conversationTypeUpdated;
      await pumpUntil(tester, () => ctx.page.messages.any(isNotice));

      expect(
        ctx.page.conversation?.conversationType,
        IsmChatConversationType.private,
      );
      expect(ctx.page.messages.where(isNotice), hasLength(1));
      expect(
        ctx.page.messages.firstWhere(isNotice).initiator,
        own ? 'You' : kOpponentName,
      );
      final row = IsmChatUtility.conversationController
          .getConversation(kGroupConversationId);
      expect(row?.conversationType, IsmChatConversationType.private);
      expect(row?.lastMessageDetails?.sentAt, 1798721969623);
      final stored = await tester.runAsync(
        () => ctx.db!.getConversation(kGroupConversationId),
      );
      // The copy fetched from the API replaces the live row, whoever it
      // resolves as the sender.
      final live = stored!.messages!;
      for (final sentByMe in [true, false]) {
        final fetched = IsmChatMessageModel.fromMap(event.payload)
            .copyWith(sentByMe: sentByMe);
        expect(
          live.keys,
          contains(IsmChatDBWrapper.storageKeyFor(live, fetched)),
        );
      }
      expect(stored.conversationType, IsmChatConversationType.private);
    }, setUpApi: (api) => api.registerSendDefaults());
  }

  test('EventModel round-trip', () {
    final event = EventModel(topic: 't', payload: {'a': 1});
    expect(EventModel.fromJson(event.toJson()).topic, 't');
    expect(event.copyWith(topic: 'x').topic, 'x');
    expect(event == event, isTrue);
  });
}
