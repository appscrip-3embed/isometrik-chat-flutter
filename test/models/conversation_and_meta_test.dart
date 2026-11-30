import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

void main() {
  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  group('IsmChatConversationModel', () {
    test('fromMap of conversationJson fills opponent and last message', () {
      final model = IsmChatConversationModel.fromMap(conversationJson());
      expect(model.conversationId, kDirectConversationId);
      expect(model.isGroup, isFalse);
      expect(model.opponentDetails?.userId, kOpponentId);
      expect(model.lastMessageDetails?.body, 'latest');
    });

    test('group conversationJson has no opponent', () {
      final model = IsmChatConversationModel.fromMap(
        conversationJson(isGroup: true, title: 'G'),
      );
      expect(model.isGroup, isTrue);
      expect(model.conversationTitle, 'G');
    });

    test('selfChatPlaceholder is not persisted until creation', () {
      final placeholder = IsmChatConversationModel.selfChatPlaceholder();
      expect(placeholder.isSelfChat, isTrue);
      expect(placeholder.conversationId, '');
      expect(placeholder.isOpponentDetailsEmpty, isFalse);
    });

    test('selfChat is not treated as deleted or empty opponent', () {
      final model = IsmChatConversationModel.fromMap({
        'conversationId': 'self-1',
        'isGroup': false,
        'selfChat': true,
        'opponentDetails': <String, dynamic>{},
      });
      expect(model.isOpponentDetailsEmpty, isFalse);
    });

    test('selfChat parses and uses self labels instead of deleted user', () {
      final model = IsmChatConversationModel.fromMap({
        'conversationId': 'self-1',
        'isGroup': false,
        'selfChat': true,
        'privateOneToOne': true,
        'opponentDetails': <String, dynamic>{},
        'conversationTitle': '',
      });
      expect(model.isSelfChat, isTrue);
      expect(model.selfChat, isTrue);
      expect(model.chatName, contains(kMeName));
      expect(model.chatName, isNot(IsmChatStrings.deletedUser));
      final roundTrip = IsmChatConversationModel.fromMap(model.toMap());
      expect(roundTrip.isSelfChat, isTrue);
    });

    test('missing selfChat on API payload is false', () {
      final model = IsmChatConversationModel.fromMap(conversationJson());
      expect(model.isSelfChat, isFalse);
    });

    test('directConversation factory round-trips through json', () {
      final original = directConversation();
      final copy = IsmChatConversationModel.fromJson(original.toJson());
      expect(copy.conversationId, original.conversationId);
      expect(copy.members, hasLength(2));
      expect(copy.copyWith(conversationTitle: 'x').conversationTitle, 'x');
    });

    test('groupConversation factory keeps admin flag', () {
      final group = groupConversation();
      expect(group.isGroup, isTrue);
      expect(group.members!.first.isAdmin, isTrue);
      expect(group.members, hasLength(3));
    });
  });

  group('IsmChatMetaData', () {
    test('fromMap reads caption aliases, contacts and reply', () {
      final model = IsmChatMetaData.fromMap({
        'captionMessage': 'hi',
        'firstName': 'Ada',
        'lastName': 'L',
        'duration': 4,
        'contacts': [
          {
            'contactName': 'A',
            'contactIdentifier': '+1',
            'contactImageUrl': '',
            'contactId': '1',
          }
        ],
        'replyMessage': {
          'parentMessageBody': 'quoted',
          'parentMessageInitiator': true,
        },
        'about': 'bio',
        'isBroadCastMessage': true,
        'groupCastId': 'g',
      });
      expect(model.caption, 'hi');
      expect(model.firstName, 'Ada');
      expect(model.duration, const Duration(seconds: 4));
      expect(model.contacts, hasLength(1));
      expect(model.replyMessage?.parentMessageBody, 'quoted');
      expect(model.aboutText?.title, 'bio');
      expect(model.isBroadCastMessage, isTrue);
      expect(IsmChatMetaData.fromJson(null).caption, isNull);
      expect(IsmChatMetaData.fromJson('').firstName, isNull);
      expect(IsmChatMetaData.fromJson(model.toJson()).firstName, 'Ada');
      expect(model.copyWith(captionMessage: 'x').caption, 'x');
    });

    test('customType string is wrapped into a map', () {
      final model = IsmChatMetaData.fromMap({'customType': 'offer'});
      expect(model.customType, {'offer': 'offer'});
    });
  });

  group('LastMessageDetails', () {
    test('fromMap of conversationJson lastMessageDetails', () {
      final details = LastMessageDetails.fromMap(
        conversationJson()['lastMessageDetails'] as Map<String, dynamic>,
      );
      expect(details.body, 'latest');
      expect(details.senderId, kOpponentId);
      expect(details.copyWith(body: 'x').body, 'x');
    });

    test('fromMap resolves body from nested details on messageDetailsUpdated',
        () {
      final details = LastMessageDetails.fromMap({
        'conversationId': kDirectConversationId,
        'messageId': 'msg-edit-1',
        'action': IsmChatActionEvents.messageDetailsUpdated.name,
        'showInConversation': true,
        'sentAt': 1,
        'senderName': kOpponentName,
        'senderId': kOpponentId,
        'messageType': 0,
        'body': '',
        'details': {'body': 'edited preview text'},
      });
      expect(details.body, 'edited preview text');
      expect(details.messageBody, 'edited preview text');
    });

    test('root body wins over nested details.body', () {
      final details = LastMessageDetails.fromMap({
        'conversationId': kDirectConversationId,
        'messageId': 'm1',
        'showInConversation': true,
        'sentAt': 1,
        'senderName': 'A',
        'messageType': 0,
        'body': 'from root',
        'details': {'body': 'from nested'},
      });
      expect(details.body, 'from root');
    });

    // Pin/unpin status rows have empty body; list subtitle comes from action.
    // Reuses [IsmChatConversationPinCoordinator.listPreviewText].
    test('conversationPinned last message shows pinned subtitle', () {
      final details = LastMessageDetails.fromMap({
        'action': IsmChatActionEvents.conversationPinned.name,
        'conversationId': kDirectConversationId,
        'conversationStatusMessage': true,
        'messageId': 'pin-1',
        'sentAt': 2,
        'userId': kMeId,
        'body': '',
      });
      expect(details.body, isEmpty);
      expect(details.messageBody, IsmChatStrings.youPinnedConversation);
    });

    test('conversationUnpinned last message shows unpinned subtitle', () {
      final details = LastMessageDetails.fromMap({
        'action': IsmChatActionEvents.conversationUnpinned.name,
        'conversationId': kDirectConversationId,
        'conversationStatusMessage': true,
        'messageId': 'unpin-1',
        'sentAt': 3,
        'userId': kMeId,
        'body': '',
      });
      expect(details.messageBody, IsmChatStrings.youUnpinnedConversation);
    });
  });

  group('IsmChatSelfChatLabels.matchesUserListSearch', () {
    test('empty query always matches', () {
      expect(IsmChatSelfChatLabels.matchesUserListSearch(''), isTrue);
      expect(IsmChatSelfChatLabels.matchesUserListSearch('   '), isTrue);
    });

    test('matches display name and message yourself subtitle', () {
      expect(
        IsmChatSelfChatLabels.matchesUserListSearch(kMeName),
        isTrue,
      );
      expect(
        IsmChatSelfChatLabels.matchesUserListSearch('message yourself'),
        isTrue,
      );
      expect(
        IsmChatSelfChatLabels.matchesUserListSearch('no-such-user'),
        isFalse,
      );
    });
  });

  group('ConversationConfigModel', () {
    test('round trip', () {
      final config = ConversationConfigModel(
        typingEvents: true,
        readEvents: false,
        pushNotifications: true,
      );
      expect(ConversationConfigModel.fromJson(config.toJson()).readEvents,
          isFalse);
      expect(config.copyWith(readEvents: true).readEvents, isTrue);
    });
  });
}
