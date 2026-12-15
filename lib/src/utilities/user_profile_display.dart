import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Title / subtitle / avatar model shared by the user profile sheet
/// ([IsmChatUserProfileSheet]) and Contact Info ([IsmChatUserInfo]), so both
/// show the same name and identifier for a user.
abstract final class IsmChatUserProfileDisplay {
  /// "First Last" from [UserDetails.metaData]; empty when neither is set.
  static String metaDataFullName(UserDetails user) =>
      '${user.metaData?.firstName ?? ''} ${user.metaData?.lastName ?? ''}'
          .trim();

  /// Prefer "First Last"; fall back to [UserDetails.userName].
  static String title(UserDetails? user) {
    if (user == null) return '';
    final fullName = metaDataFullName(user);
    return fullName.isNotEmpty ? fullName : user.userName;
  }

  /// Username when [title] shows "First Last", else an email / phone
  /// identifier. Null when there is nothing useful to show.
  static String? subtitle(UserDetails? user) {
    if (user != null && metaDataFullName(user).isNotEmpty) {
      return user.userName.isEmpty ? null : user.userName;
    }
    final identifier = (user?.userIdentifier ?? '').trim();
    if (!GetUtils.isEmail(identifier) && !GetUtils.isPhoneNumber(identifier)) {
      return null;
    }
    return identifier;
  }

  /// Conversation for [IsmChatConversationCardProfileImage] so the host
  /// `conversationInfoAssets.profileImageBuilder` applies to a user avatar.
  ///
  /// Uses the open chat or a cached conversation for [conversationId] when
  /// available; otherwise builds a local 1:1 model for [user].
  static IsmChatConversationModel? conversationForAvatar({
    required UserDetails? user,
    required String conversationId,
  }) {
    if (conversationId.isNotEmpty) {
      if (IsmChatUtility.chatPageControllerRegistered) {
        final current = IsmChatUtility.chatPageController.conversation;
        if (current?.conversationId == conversationId) return current;
      }
      if (IsmChatUtility.conversationControllerRegistered) {
        final cached = IsmChatUtility.conversationController
            .getConversation(conversationId);
        if (cached != null) return cached;
      }
    }
    if (user == null) return null;
    var targetConversationId = conversationId;
    if (targetConversationId.isEmpty &&
        IsmChatUtility.conversationControllerRegistered) {
      targetConversationId =
          IsmChatUtility.conversationController.getConversationId(user.userId);
    }
    return IsmChatConversationModel(
      messagingDisabled: false,
      isGroup: false,
      opponentDetails: user,
      unreadMessagesCount: 0,
      lastMessageDetails: null,
      lastMessageSentAt: 0,
      membersCount: 1,
      conversationId: targetConversationId,
    );
  }
}
