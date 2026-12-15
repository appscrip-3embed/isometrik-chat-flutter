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