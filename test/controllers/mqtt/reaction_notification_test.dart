import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_bootstrap.dart';

void main() {
  late IsmChatDBWrapper db;
  late FakeChatApi api;
  late IsmChatMqttController mqtt;
  late List<(String, String, Map<String, dynamic>)> shown;

  setUp(() async {
    configureChatSdk();
    db = await openTestDatabase();
    api = FakeChatApi();
    IsmChatConfig.httpClient = api.client;
    mqtt =
        Get.put(
            IsmChatMqttController(
              IsmChatMqttViewModel(
                IsmChatMqttRepository(apiWrapper: api.wrapper()),
              ),
            ),
          )
          ..userConfig = IsmChatConfig.communicationConfig.userConfig
          ..projectConfig = IsmChatConfig.communicationConfig.projectConfig;
    shown = [];
    IsmChatConfig.showNotification = (title, body, data) =>
        shown.add((title, body, data));
  });

  tearDown(() async {
    IsmChatConfig.showNotification = null;
    IsmChatL10n.setLocale(const Locale('en'));
    await resetChatSdk();
  });

  // Shape of a real `reactionAdd` event.
  Map<String, dynamic> reaction([Map<String, dynamic> extra = const {}]) => {
    'action': 'reactionAdd',
    'body': 'Acha group call uthavo',
    'conversationId': kDirectConversationId,
    'conversationTitle': null,
    'emoji': null,
    'messageId': 'm1',
    'privateOneToOne': true,
    'reactionType': 'yes',
    'reactionsCount': 1,
    'receiverIdentifier': 'id-me',
    'senderIdentifier': 'id-opponent',
    'sentAt': 1798696190398,
    'userId': kOpponentId,
    'userIdentifier': 'id-opponent',
    'userName': 'Rasika',
    'userProfileImageUrl': '',
    ...extra,
  };

  Future<void> seed({required String authorId, bool muted = false}) =>
      db.saveConversation(
        conversation:
            directConversation(
              messages: {
                '1000': message(
                  messageId: 'm1',
                ).copyWith(senderInfo: user(id: authorId)),
              },
            ).copyWith(
              members: [
                me().copyWith(pushNotification: !muted),
                user(),
              ],
            ),
      );

  Future<void> receive(Map<String, dynamic> payload) async {
    await mqtt.onMqttEvent(
      event: EventModel(topic: 's', payload: payload),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }

  test('alerts the author once', () async {
    await seed(authorId: kMeId);
    await receive(reaction());
    await receive(reaction());
    expect(shown, hasLength(1));
    expect(shown.single.$1, '👍 Rasika reacted');
    expect(shown.single.$2, 'Acha group call uthavo');
    expect(shown.single.$3['conversationId'], kDirectConversationId);
    expect(shown.single.$3['action'], 'reactionAdd');
  });

  test(
    'is silent for others, own reactions, removals and muted chats',
    () async {
      await seed(authorId: kOpponentId);
      await receive(reaction());
      await seed(authorId: kMeId);
      await receive(reaction({'userId': kMeId, 'sentAt': 2}));
      await receive(reaction({'action': 'reactionRemove', 'sentAt': 3}));
      await seed(authorId: kMeId, muted: true);
      await receive(reaction({'sentAt': 4}));
      expect(shown, isEmpty);
    },
  );

  test(
    'is silent while that chat is open, unless the app is in the background',
    () async {
      await seed(authorId: kMeId);
      final page = registerChatControllers(api).page;
      page.conversation = directConversation();
      await receive(reaction());
      expect(shown, isEmpty);
      mqtt.isAppInBackground = true;
      await receive(reaction({'sentAt': 9}));
      expect(shown, hasLength(1));
    },
  );

  test('without the stored message, receiverIdentifier decides', () async {
    api.on(
      'GET',
      '/chat/user/details',
      FakeResponse.json({
        'userId': kMeId,
        'userName': kMeName,
        'userIdentifier': 'id-me',
      }),
    );
    await receive(reaction({'receiverIdentifier': 'id-other', 'sentAt': 5}));
    await receive(reaction({'receiverIdentifier': null, 'sentAt': 6}));
    expect(shown, isEmpty);
    await receive(reaction({'sentAt': 7}));
    expect(shown, hasLength(1));
  });

  test('names the kind of message, and copes with unknown reactions', () async {
    await seed(authorId: kMeId);
    await receive(
      reaction({'body': 'AttachmentMessage:Image', 'reactionType': 'new_key'}),
    );
    await receive(
      reaction({
        'body': 'a.pdf',
        'customType': 'AttachmentMessage:File',
        'userName': '',
        'sentAt': 8,
      }),
    );
    expect(shown.map((n) => (n.$1, n.$2)), [
      ('Rasika reacted', 'Image'),
      ('👍 Someone reacted', 'Document'),
    ]);
  });
}
