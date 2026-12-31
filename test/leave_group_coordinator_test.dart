import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import 'helpers/fixtures.dart';
import 'helpers/test_bootstrap.dart';

void main() {
  tearDown(resetChatSdk);

  test('keepHistory persists leave row and removes current user from members',
      () async {
    configureChatSdk();
    final db = await openTestDatabase();
  final conv = groupConversation();
    await db.saveConversation(conversation: conv);

    await IsmChatLeaveGroupCoordinator.applyPostLeaveLocalState(
      conversationId: kGroupConversationId,
      mode: IsmChatLeaveGroupMode.keepHistory,
    );

    final saved = await db.getConversation(kGroupConversationId);
    expect(saved, isNotNull);
    expect(
      saved!.members?.any((m) => m.userId == kMeId),
      isFalse,
    );
    expect(
      saved.messages?.values.any(
        (m) => m.customType == IsmChatCustomMessageType.memberLeave,
      ),
      isTrue,
    );
    expect(
      saved.lastMessageDetails?.customType,
      IsmChatCustomMessageType.memberLeave,
    );
    expect(saved.unreadMessagesCount, 0);
    expect(saved.leftMembers, [kMeId]);
    expect(saved.hasCurrentUserLeftGroup, isTrue);
  });

  test('mode maps to server removalAction', () {
    expect(IsmChatLeaveGroupMode.keepHistory.removalAction, 'leave');
    expect(IsmChatLeaveGroupMode.deleteForMe.removalAction, 'leaveAndDelete');
  });

  test('hasCurrentUserLeftGroup honours usersOwnDetails.hasLeft', () {
    configureChatSdk();
    final conv = groupConversation();
    expect(conv.hasCurrentUserLeftGroup, isFalse);
    final left = conv.copyWith(
      usersOwnDetails: IsmChatUserOwnDetails(
        memberId: kMeId,
        isAdmin: false,
        isDeleted: false,
        hasLeft: true,
        leftAt: 1700000000000,
      ),
    );
    expect(left.hasCurrentUserLeftGroup, isTrue);
  });

  test('a user outside the members page has not left', () {
    configureChatSdk();
    final conv = groupConversation().copyWith(members: [user()]);
    expect(conv.hasCurrentUserLeftGroup, isFalse);
    expect(conv.copyWith(leftMembers: []).hasCurrentUserLeftGroup, isFalse);
    expect(
      conv.copyWith(leftMembers: [kOpponentId]).hasCurrentUserLeftGroup,
      isFalse,
    );
    expect(
      conv.copyWith(leftMembers: [kMeId]).isCurrentUserOutOfGroup,
      isTrue,
    );
  });

  test('withoutLeftMembers clears every left mark of the current user', () {
    configureChatSdk();
    final left = groupConversation().copyWith(
      leftMembers: [kMeId, kOpponentId],
      usersOwnDetails: IsmChatUserOwnDetails(
        memberId: kMeId,
        isAdmin: false,
        isDeleted: false,
        hasLeft: true,
      ),
    );
    final back = left.withoutLeftMembers([kMeId]);
    expect(back.leftMembers, [kOpponentId]);
    expect(back.hasCurrentUserLeftGroup, isFalse);
    expect(
      left.withoutLeftMembers([kOpponentId]).hasCurrentUserLeftGroup,
      isTrue,
    );
  });

  test('leftMembers: missing is unknown, and a list refresh follows the server',
      () async {
    configureChatSdk();
    expect(IsmChatConversationModel.fromMap({}).leftMembers, isNull);
    final parsed = IsmChatConversationModel.fromMap({
      'leftMembers': [kMeId],
    });
    expect(parsed.leftMembers, [kMeId]);
    expect(IsmChatConversationModel.fromJson(parsed.toJson()).leftMembers,
        [kMeId]);

    final db = await openTestDatabase();
    Future<bool> refresh(List<String>? leftMembers) async {
      await db.createAndUpdateConversation(
        groupConversation().copyWith(leftMembers: leftMembers),
      );
      final saved = await db.getConversation(kGroupConversationId);
      return saved!.hasCurrentUserLeftGroup;
    }

    expect(await refresh([kMeId]), isTrue);
    expect(await refresh(null), isTrue);
    expect(await refresh([]), isFalse);
  });

  test('deleteForMe removes conversation from local database', () async {
    configureChatSdk();
    final db = await openTestDatabase();
    await db.saveConversation(conversation: groupConversation());

    await IsmChatLeaveGroupCoordinator.applyPostLeaveLocalState(
      conversationId: kGroupConversationId,
      mode: IsmChatLeaveGroupMode.deleteForMe,
    );

    final saved = await db.getConversation(kGroupConversationId);
    expect(saved, isNull);
  });
}