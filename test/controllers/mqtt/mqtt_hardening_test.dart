import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_bootstrap.dart';

/// Pre-launch hardening: a bad MQTT payload must never reach the host app's
/// uncaught-error handler, and must not stop later events from being handled.
void main() {
  IsmChatMqttController putMqtt(FakeChatApi api) => Get.put(
        IsmChatMqttController(
          IsmChatMqttViewModel(
              IsmChatMqttRepository(apiWrapper: api.wrapper())),
        ),
      );

  chatTestWidgets('a malformed chat message is skipped; the next one lands',
      (tester, ctx) async {
    await tester.runAsync(
      () => ctx.db!.saveConversation(conversation: directConversation()),
    );
    ctx.page.conversation = directConversation();
    ctx.page.currentUser = me();
    final mqtt = putMqtt(ctx.api);

    // `reactions` entries must be strings; a map used to throw a TypeError
    // out of the MQTT listener.
    await mqtt.onMqttEvent(
      event: EventModel(
        topic: 'msg',
        payload: {
          ...messageJson(messageId: 'bad-1', senderId: kOpponentId),
          'action': 'chatMessageSent',
          'reactions': [
            {'not': 'a string'},
          ],
        },
      ),
    );
    await mqtt.onMqttEvent(
      event: EventModel(
        topic: 'msg',
        payload: {
          ...messageJson(
            messageId: 'good-1',
            body: 'still flowing',
            senderId: kOpponentId,
          ),
          'action': 'chatMessageSent',
        },
      ),
    );
    await pumpUntil(
      tester,
      () => ctx.page.messages.any((m) => m.messageId == 'good-1'),
    );
    expect(ctx.page.messages.any((m) => m.body == 'still flowing'), isTrue);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a malformed action payload does not throw',
      (tester, ctx) async {
    final mqtt = putMqtt(ctx.api);
    await mqtt.onMqttEvent(
      event: EventModel(
        topic: 'act',
        payload: {
          'action': IsmChatActionEvents.messageDelivered.name,
          'conversationId': kDirectConversationId,
          'messageId': 'm1',
          'userId': kOpponentId,
          // Strict `as int?` cast in the action model.
          'sentAt': 'not-a-number',
        },
      ),
    );
    await settle(tester);
  });

  chatTestWidgets('events after the controller closed are ignored',
      (tester, ctx) async {
    final mqtt = putMqtt(ctx.api);
    await tester.runAsync(
      () => Get.delete<IsmChatMqttController>(force: true),
    );
    expect(mqtt.isMqttDisposed, isTrue);
    await mqtt.onMqttEvent(
      event: EventModel(
        topic: 'msg',
        payload: {
          ...messageJson(messageId: 'late-1', senderId: kOpponentId),
          'action': 'chatMessageSent',
        },
      ),
    );
    await settle(tester);
    expect(ctx.page.messages.any((m) => m.messageId == 'late-1'), isFalse);
  });

  group('MqttHelper before initialize', () {
    test('subscribe, unsubscribe and dispose are safe no-ops', () {
      final helper = MqttHelper();
      expect(() => helper.subscribeTopics(['a', 'b']), returnsNormally);
      expect(() => helper.subscribeTopic('c'), returnsNormally);
      expect(() => helper.unsubscribeTopics(['a']), returnsNormally);
      expect(helper.dispose, returnsNormally);
      expect(helper.isConnected, isFalse);
    });
  });
}
