import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

void main() {
  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  group('IsmChatMessageModel.fromMap', () {
    test('parses a text message and resolveSentByMe uses senderInfo', () {
      final model = IsmChatMessageModel.fromMap(messageJson(
        senderId: kMeId,
        body: 'hi',
      ));
      expect(model.body, 'hi');
      expect(model.customType, IsmChatCustomMessageType.text);
      expect(model.sentByMe, isTrue);
      expect(model.senderInfo?.userId, kMeId);
    });

    test('sentByMe is false when opponent sent it', () {
      final model = IsmChatMessageModel.fromMap(messageJson());
      expect(model.sentByMe, isFalse);
    });

    test('falls back to senderId fields when senderInfo is missing', () {
      final model = IsmChatMessageModel.fromMap({
        'body': 'x',
        'sentAt': 1,
        'senderId': kOpponentId,
        'senderName': kOpponentName,
        'senderIdentifier': 'x@test.com',
        'senderProfileImageUrl': '',
        'conversationId': kDirectConversationId,
      });
      expect(model.senderInfo?.userId, kOpponentId);
      expect(model.sentByMe, isFalse);
    });

    test('parses attachments, mentions, reactions map and events', () {
      final model = IsmChatMessageModel.fromMap({
        ...messageJson(),
        'attachments': [attachment(IsmChatMediaType.image).toMap()],
        'mentionedUsers': [user().toMap()],
        'reactions': {
          'yes': [kMeId, kOpponentId],
        },
        'events': {
          'updateUnreadCount': true,
          'sendPushNotification': false,
        },
        'deliveredTo': [
          {'userId': kOpponentId, 'timestamp': 1},
        ],
        'readBy': [
          {'userId': kOpponentId, 'timestamp': 2},
        ],
        'metaData': {
          'caption': 'cap',
          'contacts': [
            {
              'contactName': 'Alice',
              'contactIdentifier': '+1',
              'contactImageUrl': '',
              'contactId': 'c',
            }
          ],
        },
      });
      expect(model.attachments, hasLength(1));
      expect(model.mentionedUsers, hasLength(1));
      expect(model.reactions, isNotEmpty);
      expect(model.metaData?.caption, 'cap');
      expect(model.events?.updateUnreadCount, isTrue);
    });

    test('action-only customType comes from action string', () {
      final model = IsmChatMessageModel.fromMap({
        'body': '',
        'sentAt': 1,
        'action': 'conversationCreated',
        'conversationId': kDirectConversationId,
      });
      expect(model.customType, IsmChatCustomMessageType.conversationCreated);
    });

    test('broadcast meta uses groupCastId for decryption id', () {
      final model = IsmChatMessageModel.fromMap({
        'body': 'hello',
        'sentAt': 1,
        'conversationId': 'c',
        'customType': 'text',
        'metaData': {
          'isBroadCastMessage': true,
          'groupCastId': 'gcast',
        },
      });
      expect(model.body, 'hello');
      expect(model.metaData?.isBroadCastMessage, isTrue);
    });
  });

  group('tolerant server payloads', () {
    test('int ids, numeric strings, string metaData and reaction maps', () {
      final model = IsmChatMessageModel.fromMap({
        'messageId': 'm-1',
        'body': 'hi',
        'conversationId': kDirectConversationId,
        'sentAt': '1700',
        'senderId': 42,
        'senderMetaData': 'not a map',
        'customType': 1,
        'metaData': '{"locationAddress":"Pune"}',
        'messageType': 0.0,
        'reactions': [
          {
            'emojiKey': 'like',
            'userIds': ['u1'],
          },
          '{"emojiKey":"love","userIds":["u2"]}',
        ],
      });
      expect(model.sentAt, 1700);
      expect(model.senderInfo?.userId, '42');
      expect(model.customType, IsmChatCustomMessageType.text);
      expect(model.metaData?.locationAddress, 'Pune');
      expect(model.reactions?.map((r) => r.emojiKey), ['like', 'love']);
    });

    test('reactions as an emoji map tolerate null user lists', () {
      final model = IsmChatMessageModel.fromMap({
        'messageId': 'm-2',
        'body': '',
        'sentAt': 1,
        'reactions': {
          'like': ['u1', 7],
          'love': null,
        },
      });
      final byKey = {for (final r in model.reactions!) r.emojiKey: r.userIds};
      expect(byKey['like'], ['u1', '7']);
      expect(byKey['love'], isEmpty);
    });

    test('MQTT action numbers and ids of other types do not throw', () {
      final action = IsmChatMqttActionModel.fromMap({
        'action': IsmChatActionEvents.messageDelivered.name,
        'conversationId': kDirectConversationId,
        'messageId': 'm1',
        'sentAt': 12.0,
        'senderId': 99,
        'reactionsCount': '3',
        'customType': 1,
      });
      expect(action.sentAt, 12);
      expect(action.senderId, '99');
      expect(action.reactionsCount, 3);
    });
  });

  group('stored-row parsing', () {
    test('a non-empty lastReadAt survives a storage round trip', () {
      final original = message(sentAt: 3)
        ..lastReadAt = const [IsmChatLastReadAt(userId: 'u1', readAt: 9)];
      final restored = IsmChatMessageModel.fromJson(original.toJson());
      expect(restored.lastReadAt, hasLength(1));
      expect(restored.lastReadAt?.first.userId, 'u1');
    });

    test('lastReadAt from the API (userId → time map) is parsed', () {
      expect(
        IsmChatMessageModel.parseLastReadAt({'u1': 5, 'u2': 6}),
        hasLength(2),
      );
      expect(IsmChatMessageModel.parseLastReadAt('junk'), isEmpty);
    });
  });

  group('IsmChatMessageModel.resolveSentByMe', () {
    test('uses initiator / userId / createdBy fallbacks', () {
      expect(
        IsmChatMessageModel.resolveSentByMe(
          IsmChatMessageModel(
            body: '',
            customType: IsmChatCustomMessageType.text,
            sentAt: 1,
            sentByMe: false,
            initiatorId: kMeId,
          ),
        ),
        isTrue,
      );
      expect(
        IsmChatMessageModel.resolveSentByMe(
          IsmChatMessageModel(
            body: '',
            customType: IsmChatCustomMessageType.text,
            sentAt: 1,
            sentByMe: false,
            userId: kOpponentId,
          ),
        ),
        isFalse,
      );
      expect(
        IsmChatMessageModel.resolveSentByMe(
          IsmChatMessageModel(
            body: '',
            customType: IsmChatCustomMessageType.text,
            sentAt: 1,
            sentByMe: false,
            createdBy: kMeId,
          ),
        ),
        isTrue,
      );
    });
  });

  group('IsmChatMessageModel.contacts', () {
    test('metadata contacts win over a JSON body (no decode per build)', () {
      final model = message(
        body: '[{"id":"c1","displayName":"Bob"}]',
        customType: IsmChatCustomMessageType.contact,
        metaData: IsmChatMetaData(
          contacts: [IsmChatContactMetaDatModel(contactName: 'Alice')],
        ),
      );
      expect(model.contacts.single.contactName, 'Alice');
    });

    test('a body that is not JSON falls back to metadata', () {
      final model = message(
        body: 'not json',
        customType: IsmChatCustomMessageType.contact,
      );
      expect(model.contacts, isEmpty);
    });

    test('empty body uses metadata instead of jsonDecode', () {
      final model = message(
        body: '',
        customType: IsmChatCustomMessageType.contact,
        metaData: IsmChatMetaData(
          contacts: [
            IsmChatContactMetaDatModel(contactName: 'Alice'),
          ],
        ),
      );
      expect(model.contacts, hasLength(1));
      expect(model.contacts.first.contactName, 'Alice');
    });

    test('Contact body uses metadata', () {
      final model = message(
        body: IsmChatStrings.contact,
        customType: IsmChatCustomMessageType.contact,
        metaData: IsmChatMetaData(
          contacts: [
            IsmChatContactMetaDatModel(contactName: 'Bob'),
          ],
        ),
      );
      expect(model.contacts.single.contactName, 'Bob');
    });
  });

  group('isWideMediaBubble', () {
    // Keep in sync with surfaces that use
    // [IsmChatMediaGridLayout.chatMediaBubbleMaxWidth].
    test('media-width cards include file, contact, location, link', () {
      final msgs = attachmentMessages();
      expect(msgs[IsmChatCustomMessageType.file]!.isWideMediaBubble, isTrue);
      expect(msgs[IsmChatCustomMessageType.contact]!.isWideMediaBubble, isTrue);
      expect(
        msgs[IsmChatCustomMessageType.location]!.isWideMediaBubble,
        isTrue,
      );
      expect(
        message(customType: IsmChatCustomMessageType.link, body: 'https://a.com')
            .isWideMediaBubble,
        isTrue,
      );
      expect(
        message(body: 'see https://example.com').isWideMediaBubble,
        isTrue,
      );
      expect(message(body: 'plain text').isWideMediaBubble, isFalse);
      expect(msgs[IsmChatCustomMessageType.audio]!.isWideMediaBubble, isFalse);
    });
  });

  group('fixtures', () {
    test('every attachment message has the matching custom type', () {
      attachmentMessages().forEach((type, msg) {
        expect(msg.customType, type);
        if (type != IsmChatCustomMessageType.contact) {
          expect(msg.attachments, isNotEmpty);
        }
      });
    });

    test('copyWith and toMap keep conversation id', () {
      final original = message(body: 'keep');
      final copy = original.copyWith(body: 'changed');
      expect(copy.body, 'changed');
      expect(copy.conversationId, original.conversationId);
      expect(original.toMap()['conversationId'], kDirectConversationId);
    });
  });

  test('a group type change is a notice, also when cached as empty text', () {
    for (final customType in [null, 'AttachmentMessage:Text']) {
      final message = IsmChatMessageModel.fromMap({
        'conversationId': 'c1',
        'action': 'conversationTypeUpdated',
        'body': '',
        if (customType != null) 'customType': customType,
      });
      expect(
        IsmChatMessageModel.resolveCustomType(message),
        IsmChatCustomMessageType.conversationTypeUpdated,
      );
    }
  });
}
