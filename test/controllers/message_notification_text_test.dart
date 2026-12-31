import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/message_handlers.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/utilities.dart';

void main() {
  IsmChatMessageModel message(Map<String, dynamic> fields) =>
      IsmChatMessageModel.fromMap({
        'body': '@Shweta k',
        'sentAt': 1,
        'conversationId': 'c1',
        'conversationTitle': 'Diwali Party',
        'senderInfo': {'userId': 'u-kabeer', 'userName': 'kabeer'},
        ...fields,
      });

  test('title comes from the payload', () {
    const title = 'kabeer mentioned you in Diwali Party';
    expect(
      resolveMessageNotificationTitle(message({'notificationTitle': title})),
      title,
    );
  });

  test('title falls back to the group name when empty', () {
    for (final value in [null, '', '  ']) {
      expect(
        resolveMessageNotificationTitle(message({'notificationTitle': value})),
        'Diwali Party',
      );
    }
  });

  test('body comes from the payload', () {
    expect(
      resolveMessageNotificationBody(message({'notificationBody': 'Hi there'})),
      'Hi there',
    );
  });

  test('body falls back to the message text when empty', () {
    for (final value in [null, '', '  ']) {
      expect(
        resolveMessageNotificationBody(message({'notificationBody': value})),
        '@Shweta k',
      );
    }
  });

  test('body of an encrypted message is never its cipher text', () {
    expect(
      resolveMessageNotificationBody(
        message({'encrypted': true, 'notificationBody': 'c2VjcmV0'}),
      ),
      '@Shweta k',
    );
  });

  test('a document without a notification body says so, not its file name', () {
    expect(
      resolveMessageNotificationBody(
        message({'customType': 'AttachmentMessage:File', 'body': 'a.pdf'}),
      ),
      IsmChatStrings.document,
    );
  });
}
