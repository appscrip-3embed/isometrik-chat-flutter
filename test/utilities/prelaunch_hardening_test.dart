import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// Values from other platforms and early/late SDK calls must not throw into
/// the host app.
void main() {
  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  group('wallpaper colours', () {
    test('parses #RRGGBB, #RGB and AARRGGBB', () {
      expect('#112233'.toColor, const Color(0xff112233));
      expect('#fff'.toColor, const Color(0xffffffff));
      expect('80112233'.toColor, const Color(0x80112233));
    });

    test('returns null for values it cannot read', () {
      expect('rgb(1,2,3)'.toColor, isNull);
      expect('red'.toColor, isNull);
      expect(''.toColor, isNull);
    });
  });

  test('map links the SDK cannot parse give no position', () {
    expect('https://maps.app.goo.gl/abc'.tryPosition, isNull);
    expect('not a link'.tryPosition, isNull);
    final position =
        'https://www.google.com/maps/search/?api=1&query=18.5%2C73.8'
            .tryPosition;
    expect(position?.latitude, 18.5);
    expect(position?.longitude, 73.8);
  });

  test('unknown reaction keys are skipped, not thrown', () {
    expect(IsmChatEmoji.tryFromValue('no-such-emoji'), isNull);
    expect(IsmChatEmoji.tryFromValue(null), isNull);
    expect(
      IsmChatEmoji.tryFromValue(IsmChatEmoji.values.first.value),
      IsmChatEmoji.values.first,
    );
    // No chat list controller and an unknown key: empty preview text.
    expect('no-such-emoji'.reactionString, '');
  });

  test('actions with the same sentAt are not collapsed into one', () {
    final mqtt = IsmChatMqttController(
      IsmChatMqttViewModel(
        IsmChatMqttRepository(apiWrapper: FakeChatApi().wrapper()),
      ),
    );
    IsmChatMqttActionModel action(String memberId) => IsmChatMqttActionModel(
          sentAt: 100,
          action: IsmChatActionEvents.addAdmin,
          conversationId: kGroupConversationId,
          memberId: memberId,
        );
    expect(mqtt.markActionHandled(action('a')), isTrue);
    expect(mqtt.markActionHandled(action('b')), isTrue);
    // A redelivery of the same action is still dropped.
    expect(mqtt.markActionHandled(action('a')), isFalse);
  });

  test('public conversation APIs are no-ops before the chat list exists',
      () async {
    expect(Get.isRegistered<IsmChatConversationsController>(), isFalse);
    final delegate = IsmChatDelegate();
    expect(
      await delegate.updateConversationNotifications(
        conversationId: kDirectConversationId,
        pushNotification: true,
      ),
      isFalse,
    );
    await delegate.updateConversation(
      conversationId: kDirectConversationId,
      metaData: IsmChatMetaData(),
    );
    await delegate.deleteChat(kDirectConversationId);
    expect(await delegate.deleteChatFormDB('x'), isFalse);
  });
}
