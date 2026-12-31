// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
/// Model-related extensions for the Isometrik Chat Flutter SDK.
///
/// This file contains extensions on SDK model classes like IsmChatConversationModel,
/// IsmChatMessageModel, LastMessageDetails, etc. for common model operations.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Shared labels for private self chats (`selfChat: true` on the API).
///
/// Reuse from list rows, headers, and search — do not read [IsmChatConversationModel
/// .opponentDetails] or [IsmChatConversationModel.conversationTitle] for these rows.
class IsmChatSelfChatLabels {
  IsmChatSelfChatLabels._();

  static String _labelFromUserDetails(UserDetails? user) {
    if (user == null) return '';
    final display = user.displayName.trim();
    if (display.isNotEmpty) return display;
    final identifier = user.userIdentifier.trim();
    if (identifier.isNotEmpty && !identifier.contains('@')) return identifier;
    return user.userId.trim();
  }

  /// Signed-in user for self-chat UI before the API returns [members].
  ///
  /// Prefers [IsmChatConversationsController.userDetails] (profile/name from
  /// user API) over bare [IsmChatUserConfig] so placeholders match the header
  /// after conversation details load.
  static UserDetails signedInUserMember() {
    final config = IsmChatConfig.communicationConfig.userConfig;
    final currentUserId = config.userId.trim();

    if (IsmChatUtility.conversationControllerRegistered) {
      final details = IsmChatUtility.conversationController.userDetails;
      if (details != null && details.userId.trim() == currentUserId) {
        final hasLabel = _labelFromUserDetails(details).isNotEmpty;
        final hasAvatar = details.profileUrl.trim().isNotEmpty;
        if (hasLabel || hasAvatar) {
          return details;
        }
      }
    }

    return UserDetails(
      userProfileImageUrl: config.userProfile?.trim() ?? '',
      userName: config.userName?.trim() ?? '',
      userIdentifier: config.userEmail?.trim() ?? '',
      userId: currentUserId,
      online: false,
      lastSeen: 0,
    );
  }

  static String get currentUserBaseName {
    final fromProfile = _labelFromUserDetails(signedInUserMember());
    if (fromProfile.isNotEmpty && !fromProfile.contains('@')) {
      return fromProfile;
    }
    final user = IsmChatConfig.communicationConfig.userConfig;
    final userName = user.userName?.trim() ?? '';
    if (userName.isNotEmpty) return userName;
    if (fromProfile.isNotEmpty) return fromProfile;
    final email = user.userEmail?.trim() ?? '';
    if (email.isNotEmpty) return email;
    return user.userId;
  }

  static String get displayName =>
      '${currentUserBaseName} ${IsmChatStrings.selfChatYouSuffix}'.trim();

  /// Prefer [conversation] `members` / API name before init [IsmChatUserConfig].
  static String displayNameFor(IsmChatConversationModel? conversation) {
    if (conversation != null) {
      final currentUserId =
          IsmChatConfig.communicationConfig.userConfig.userId.trim();
      UserDetails? selfMember;
      for (final member in conversation.members ?? const <UserDetails>[]) {
        if (member.userId.trim() == currentUserId) {
          selfMember = member;
          break;
        }
      }
      final fromMember = _labelFromUserDetails(selfMember);
      if (fromMember.isNotEmpty) {
        return '$fromMember ${IsmChatStrings.selfChatYouSuffix}'.trim();
      }
      final createdBy = (conversation.createdBy ?? '').trim();
      final createdByName = (conversation.createdByUserName ?? '').trim();
      if (createdBy.isNotEmpty &&
          createdBy == currentUserId &&
          createdByName.isNotEmpty) {
        return '$createdByName ${IsmChatStrings.selfChatYouSuffix}'.trim();
      }
    }
    return displayName;
  }

  static String get profileUrl {
    final fromMember = signedInUserMember().profileUrl.trim();
    if (fromMember.isNotEmpty) return fromMember;
    return IsmChatConfig.communicationConfig.userConfig.userProfile?.trim() ??
        '';
  }

  static String profileUrlFor(IsmChatConversationModel? conversation) {
    if (conversation != null) {
      final currentUserId =
          IsmChatConfig.communicationConfig.userConfig.userId.trim();
      for (final member in conversation.members ?? const <UserDetails>[]) {
        if (member.userId.trim() == currentUserId) {
          final url = member.profileUrl.trim();
          if (url.isNotEmpty) return url;
          break;
        }
      }
    }
    return profileUrl;
  }

  /// Filters the self-chat row in [IsmChatCreateConversationView] user search.
  static bool matchesUserListSearch(String searchQuery) {
    final query = searchQuery.trim();
    if (query.isEmpty) return true;
    return displayName.didMatch(query) ||
        IsmChatStrings.messageYourself.didMatch(query);
  }
}

/// Self-chat helpers on [IsmChatConversationModel].
extension SelfChatConversation on IsmChatConversationModel {
  String get selfChatDisplayName => IsmChatSelfChatLabels.displayNameFor(this);

  String get selfChatProfileUrl => IsmChatSelfChatLabels.profileUrlFor(this);
}

/// Extension for IsmChatConversationModel to check block status.
extension BlockStatus on IsmChatConversationModel {
  /// True when the signed-in user is a group admin.
  bool get isCurrentUserGroupAdmin =>
      usersOwnDetails?.isAdmin ??
      (members ?? []).any(
        (member) =>
            member.userId.trim() ==
                IsmChatConfig.communicationConfig.userConfig.userId.trim() &&
            member.isAdmin,
      );

  /// Current signed-in user's entry in [members], if present.
  UserDetails? get currentUserMember {
    final currentUserId =
        IsmChatConfig.communicationConfig.userConfig.userId.trim();
    if (currentUserId.isEmpty) return null;
    for (final member in members ?? const <UserDetails>[]) {
      if (member.userId.trim() == currentUserId) {
        return member;
      }
    }
    return null;
  }

  /// The other participant in a 1:1 chat — used for online / last-seen display.
  ///
  /// Conversation APIs sometimes put the signed-in user in [opponentDetails] or
  /// attach the current user's activity to that field. When [members] is
  /// available, prefer the non-self member for presence.
  UserDetails? get resolvedOpponentDetails {
    if (isGroup == true) return opponentDetails;

    final currentUserId =
        IsmChatConfig.communicationConfig.userConfig.userId.trim();
    if (currentUserId.isEmpty) return opponentDetails;

    UserDetails? otherMember;
    for (final member in members ?? const <UserDetails>[]) {
      final memberId = member.userId.trim();
      if (memberId.isNotEmpty && memberId != currentUserId) {
        otherMember = member;
        break;
      }
    }

    final opponentId = (opponentDetails?.userId ?? '').trim();
    final opponentPointsToSelf =
        opponentId.isNotEmpty && opponentId == currentUserId;

    if (opponentPointsToSelf || opponentId.isEmpty) {
      return otherMember ?? opponentDetails;
    }

    // opponentDetails identifies the other user — merge fresher presence from members.
    if (otherMember != null && otherMember.userId.trim() == opponentId) {
      final opponent = opponentDetails!;
      return opponent.copyWith(
        online: otherMember.online ?? opponent.online,
        lastSeen: _preferPresenceTimestamp(
          otherMember.lastSeen,
          opponent.lastSeen,
        ),
      );
    }

    return opponentDetails;
  }

  /// Returns a copy with [opponentDetails] corrected for 1:1 presence display.
  ///
  /// Call after conversation-details / list API responses before persisting.
  IsmChatConversationModel normalizeOpponentDetails() {
    if (isSelfChat) return this;
    if (isGroup == true) return this;
    final resolved = resolvedOpponentDetails;
    if (resolved == null) return this;
    if (resolved.userId == opponentDetails?.userId &&
        resolved.online == opponentDetails?.online &&
        resolved.lastSeen == opponentDetails?.lastSeen) {
      return this;
    }
    return copyWith(opponentDetails: resolved);
  }

  /// Whether the current user should receive push for this conversation.
  ///
  /// Prefers per-member `pushNotification` from conversations / details APIs.
  /// Falls back to conversation-level flags for older cached data.
  bool get isPushNotificationEnabled {
    final member = currentUserMember;
    if (member != null) {
      return member.pushNotification;
    }
    return config?.pushNotifications ?? pushNotifications ?? true;
  }

  /// Returns true if chatting is allowed (messaging is not disabled).
  bool get isChattingAllowed => !(messagingDisabled ?? false);

  /// True when the signed-in user is no longer a member of this group.
  ///
  /// Reads only what the server (or a live leave / removal event) says about
  /// this user. [members] is just the first page in a large group, so a user
  /// missing from it may still be a member.
  bool get hasCurrentUserLeftGroup {
    if (isGroup != true) return false;
    if (usersOwnDetails?.hasLeft == true) return true;
    final currentUserId =
        IsmChatConfig.communicationConfig.userConfig.userId.trim();
    if (currentUserId.isEmpty) return false;
    return leftMembers?.any((id) => id.trim() == currentUserId) ?? false;
  }

  /// Records that the users in [ids] left or were removed.
  IsmChatConversationModel withLeftMembers(Iterable<String> ids) =>
      copyWith(leftMembers: {...?leftMembers, ...ids}.toList());

  /// Records that the users in [ids] are members (again).
  IsmChatConversationModel withoutLeftMembers(Iterable<String> ids) {
    final joined = ids.map((id) => id.trim()).toSet();
    final currentUserId =
        IsmChatConfig.communicationConfig.userConfig.userId.trim();
    return copyWith(
      leftMembers:
          leftMembers?.where((id) => !joined.contains(id.trim())).toList(),
      usersOwnDetails: joined.contains(currentUserId)
          ? usersOwnDetails?.copyWith(hasLeft: false)
          : null,
    );
  }

  /// True when this is a group the signed-in user has left or was removed
  /// from (but not deleted): history is visible, sending / replying is not.
  bool get isCurrentUserOutOfGroup =>
      isGroup == true &&
      (hasCurrentUserLeftGroup || isLastMessageCurrentUserRemovedFromGroup);

  /// Whether the last system message indicates the current user was removed
  /// or left *this* conversation (matched by [conversationId]).
  bool get isLastMessageCurrentUserRemovedFromGroup {
    if (isGroup != true) return false;
    final currentUserId =
        IsmChatConfig.communicationConfig.userConfig.userId.trim();
    final last = lastMessageDetails;
    if (last == null || currentUserId.isEmpty) return false;
    if (last.conversationId.isNotEmpty &&
        last.conversationId != conversationId) {
      return false;
    }
    if (last.userId != currentUserId) return false;
    return last.customType == IsmChatCustomMessageType.removeMember ||
        last.customType == IsmChatCustomMessageType.memberLeave;
  }

  /// True when the latest preview is `removeMember` for the signed-in user
  /// (admin removed them — not voluntary leave). Used for composer banner copy.
  bool get isCurrentUserRemovedFromGroup {
    if (isGroup != true) return false;
    final currentUserId =
        IsmChatConfig.communicationConfig.userConfig.userId.trim();
    if (currentUserId.isEmpty) return false;

    final last = lastMessageDetails;
    if (last == null) return false;
    if (last.conversationId.isNotEmpty &&
        last.conversationId != conversationId) {
      return false;
    }
    if (last.customType != IsmChatCustomMessageType.removeMember) {
      return false;
    }

    final subjectId = (last.userId ?? last.memberId ?? '').trim();
    return subjectId.isNotEmpty && subjectId == currentUserId;
  }

  /// Returns true if the conversation is blocked by the current user.
  bool get isBlockedByMe {
    if (isChattingAllowed) {
      return false;
    }
    var controller = IsmChatUtility.conversationController;
    var blockedList = controller.blockUsers.map((e) => e.userId);
    return blockedList.contains(opponentDetails?.userId);
  }
}

int? _preferPresenceTimestamp(int? primary, int? fallback) {
  final primaryValue = primary ?? 0;
  final fallbackValue = fallback ?? 0;
  if (primaryValue > 0) return primaryValue;
  if (fallbackValue > 0) return fallbackValue;
  return null;
}

/// Extension for IsmChatConversationModel to get typing users and message status.
extension ModelConversion on IsmChatConversationModel {
  /// Gets the MQTT controller instance.
  IsmChatMqttController get _mqttController =>
      Get.find<IsmChatMqttController>();

  /// Returns a formatted string of typing users.
  String get typingUsers {
    var users = _mqttController.typingUsers
        .where(
          (u) => u.conversationId == conversationId,
        )
        .toList()
        .unique()
      ..sort(
        (a, b) => a.userName.toLowerCase().compareTo(b.userName.toLowerCase()),
      );

    return isGroup == true
        ? '${users.map((e) => e.userName).join(', ')} is ${IsmChatStrings.typing}'
        : IsmChatStrings.typing;
  }

  /// Returns true if someone is typing in this conversation.
  bool get isSomeoneTyping => _mqttController.typingUsers
      .map((e) => e.conversationId)
      .contains(conversationId);

  /// Returns a widget showing the sender name for group messages.
  Widget get sender {
    if (!(isGroup ?? false) ||
        lastMessageDetails!.messageBody.isEmpty ||
        // Pin/unpin copy already starts with "You have…".
        IsmChatConversationPinCoordinator.isStatusAction(
            lastMessageDetails?.action) ||
        [IsmChatCustomMessageType.memberLeave]
            .contains(lastMessageDetails?.customType)) {
      return const SizedBox.shrink();
    }

    var senderName = lastMessageDetails?.sentByMe == true
        ? 'You'
        : lastMessageDetails?.senderName;

    if ((senderName ?? '').trim().isEmpty) {
      return const SizedBox.shrink();
    }

    final listSubtitleStyle =
        IsmChatConfig.chatTheme.chatListCardThemData?.senderTextStyle ??
            IsmChatStyles.w400Black12;

    return Text(
      '$senderName: ',
      style: listSubtitleStyle,
    );
  }

  /// Returns a widget showing the read/delivered status icon.
  Widget get readCheck {
    try {
      if (!(lastMessageDetails?.sentByMe ?? false)) {
        return IsmChatDimens.box0;
      }
      if (lastMessageDetails?.messageBody.isEmpty == true) {
        return IsmChatDimens.box0;
      }
      // Pin/unpin are user-only status events, not delivered messages.
      if (IsmChatConversationPinCoordinator.isStatusAction(
          lastMessageDetails?.action)) {
        return IsmChatDimens.box0;
      }

      if ([
        IsmChatCustomMessageType.addMember,
        IsmChatCustomMessageType.removeMember,
        IsmChatCustomMessageType.addAdmin,
        IsmChatCustomMessageType.removeAdmin,
        IsmChatCustomMessageType.unblock,
        IsmChatCustomMessageType.block,
        IsmChatCustomMessageType.deletedForEveryone,
        IsmChatCustomMessageType.memberJoin,
        IsmChatCustomMessageType.memberLeave,
        IsmChatCustomMessageType.conversationCreated,
        IsmChatCustomMessageType.conversationImageUpdated,
        IsmChatCustomMessageType.conversationTitleUpdated,
        IsmChatCustomMessageType.conversationTypeUpdated,
      ].contains(lastMessageDetails!.customType)) {
        return IsmChatDimens.box0;
      }

      // Some backends omit `isGroup` for 1:1 conversations; treat null as false
      // so read receipts don't silently disappear due to a null-assert.
      final isGrp = isGroup ?? false;

      // Chat list can override message status colors separately from chat page.
      final statusTheme =
          IsmChatConfig.chatTheme.chatListCardThemData?.messageStatusTheme ??
              IsmChatConfig.chatTheme.chatPageTheme?.messageStatusTheme;
      var deliveredToAll = false;
      var readByAll = false;
      if (!isGrp) {
        // this means not recieved by the user
        if (lastMessageDetails?.deliverCount != 0) {
          deliveredToAll = true;
          // this means not read by the user
          if (lastMessageDetails?.readCount != 0) {
            readByAll = true;
          }
        }
      } else {
        final totalMembers = membersCount ?? 0;
        if (totalMembers != 0 &&
            totalMembers == lastMessageDetails?.deliverCount) {
          deliveredToAll = true;
          if (totalMembers == lastMessageDetails?.readCount) {
            readByAll = true;
          }
        }
      }

      return lastMessageDetails?.messageId.isEmpty == true
          ? lastMessageDetails?.isInvalidMessage == true
              ? Icon(
                  Icons.error_outlined,
                  color:
                      statusTheme?.inValidIconColor ?? IsmChatColors.greyColor,
                  size: statusTheme?.checkSize ??
                      IsmChatConfig.chatTheme.chatListCardThemData?.iconSize ??
                      IsmChatDimens.sixteen,
                )
              : Icon(
                  Icons.watch_later_outlined,
                  color:
                      statusTheme?.unreadCheckColor ?? IsmChatColors.greyColor,
                  size: statusTheme?.checkSize ??
                      IsmChatConfig.chatTheme.chatListCardThemData?.iconSize ??
                      IsmChatDimens.sixteen,
                )
          : IsmChatProperties.chatPageProperties.features.contains(
              IsmChatFeature.showMessageStatus,
            )
              ? Icon(
                  // If readByAll is true, deliveredToAll must also be true
                  // Always show double checkmark if read
                  readByAll || deliveredToAll
                      ? Icons.done_all_rounded
                      : Icons.done_rounded,
                  color: readByAll
                      ? statusTheme?.readCheckColor ?? IsmChatColors.blueColor
                      : statusTheme?.unreadCheckColor ??
                          IsmChatColors.greyColor,
                  size: statusTheme?.checkSize ??
                      IsmChatConfig.chatTheme.chatListCardThemData?.iconSize ??
                      IsmChatDimens.sixteen,
                )
              : IsmChatDimens.box0;
    } catch (e, st) {
      IsmChatLog.error(e, st);
      return const SizedBox.shrink();
    }
  }
}

/// Helpers to detect GIF/sticker rows in the conversation list preview.
extension LastMessageMediaPreview on LastMessageDetails {
  bool get isGifLastMessage {
    final normalized = body.trim().toLowerCase();
    return normalized == IsmChatStrings.gif.toLowerCase() ||
        normalized == 'gif';
  }

  bool get isStickerLastMessage {
    final normalized = body.trim().toLowerCase();
    return normalized == IsmChatStrings.sticker.toLowerCase() ||
        normalized == 'sticker';
  }
}

/// Builds list-preview copy for group system rows from [LastMessageDetails].
extension LastMessageGroupBannerPreview on LastMessageDetails {
  IsmChatMessageModel get _groupBannerMessageStub => IsmChatMessageModel(
        body: body,
        customType: customType,
        sentAt: sentAt,
        sentByMe: sentByMe,
        initiatorId: initiatorId,
        initiatorName: senderName,
        userId: userId ?? senderId,
        userName: senderName,
        memberId: memberId,
        memberName: memberName,
      );

  String groupSystemListPreview() {
    switch (customType) {
      case IsmChatCustomMessageType.removeMember:
        return _groupBannerMessageStub.groupAddRemoveMemberBannerText(
          isAdded: false,
        );
      case IsmChatCustomMessageType.addMember:
        final names = (members ?? []).join(', ');
        if (names.isNotEmpty) {
          final stub = _groupBannerMessageStub.copyWith(
            memberName: memberName ?? names,
          );
          if (stub.isCurrentUserAmongAddedMembers) {
            return stub.groupAddRemoveMemberBannerText(isAdded: true);
          }
          return IsmChatStrings.addedMembersToGroup(
            initiator: stub.initiator,
            members: names,
          );
        }
        return _groupBannerMessageStub.groupAddRemoveMemberBannerText(
          isAdded: true,
        );
      case IsmChatCustomMessageType.memberLeave:
        return _groupBannerMessageStub.groupMemberLeaveBannerText();
      case IsmChatCustomMessageType.memberJoin:
        return _groupBannerMessageStub.groupMemberJoinBannerText();
      default:
        return '';
    }
  }
}

/// Extension for LastMessageDetails to get message body and icon.
extension LastMessageBody on LastMessageDetails {
  /// Returns the formatted message body based on custom type.
  String get messageBody {
    // Pin/unpin status last messages have no body; synthesize the subtitle
    // here so every list card (default + host builders) stays consistent.
    // See [IsmChatConversationPinCoordinator.listPreviewText].
    final pinPreview = IsmChatConversationPinCoordinator.listPreviewText(action);
    if (pinPreview != null) {
      return pinPreview;
    }
    switch (customType) {
      case IsmChatCustomMessageType.reply:
        //return 'Replied to $body';
        if (metaData?.replyMessage?.forMessageType ==
            IsmChatCustomMessageType.plainText) {
          return _plainTextPreview;
        }
        return body;
      case IsmChatCustomMessageType.plainText:
        return _plainTextPreview;
      case IsmChatCustomMessageType.image:
        if (isStickerLastMessage) {
          return IsmChatStrings.sticker;
        }
        if (isGifLastMessage) {
          return IsmChatStrings.gif;
        }
        return IsmChatStrings.image;
      case IsmChatCustomMessageType.video:
        return 'Video';
      case IsmChatCustomMessageType.audio:
        return 'Audio';
      case IsmChatCustomMessageType.file:
        return 'Document';
      case IsmChatCustomMessageType.multipleAttachments:
        return IsmChatUtility.resolveMultipleAttachmentsPreviewLabel(
          body: body,
          metaData: metaData,
        );
      case IsmChatCustomMessageType.location:
        return 'Location';
      case IsmChatCustomMessageType.block:
        final isInitiatedByMe =
            IsmChatConfig.communicationConfig.userConfig.userId == initiatorId;
        return isInitiatedByMe
            ? IsmChatStrings.youBlockUser
            : IsmChatStrings.youareBlocked;
      case IsmChatCustomMessageType.contact:
        return 'Contact';
      case IsmChatCustomMessageType.unblock:
        final isInitiatedByMe =
            IsmChatConfig.communicationConfig.userConfig.userId == initiatorId;
        return isInitiatedByMe
            ? 'You unblocked this user'
            : 'You are unblocked';

      case IsmChatCustomMessageType.conversationCreated:
        return 'Conversation created';
      case IsmChatCustomMessageType.conversationImageUpdated:
        return 'Changed this group profile';
      case IsmChatCustomMessageType.conversationTitleUpdated:
        return 'Changed this group title';
      case IsmChatCustomMessageType.conversationTypeUpdated:
        return 'Changed this group type';
      case IsmChatCustomMessageType.removeMember:
      case IsmChatCustomMessageType.addMember:
      case IsmChatCustomMessageType.memberLeave:
        final preview = groupSystemListPreview();
        if (preview.isNotEmpty) {
          return preview;
        }
        if (customType == IsmChatCustomMessageType.addMember) {
          return 'Added ${(members ?? []).join(', ')}';
        }
        if (customType == IsmChatCustomMessageType.removeMember) {
          return 'Removed ${(members ?? []).join(', ')}';
        }
        return IsmChatStrings.memberLeftTheGroup(
          senderName.isNotEmpty ? senderName : 'Someone',
        );
      case IsmChatCustomMessageType.addAdmin:
        return 'Added $adminOpponentName as an Admin';
      case IsmChatCustomMessageType.removeAdmin:
        return 'Remove $adminOpponentName as an Admin';
      case IsmChatCustomMessageType.memberJoin:
        final joinPreview = groupSystemListPreview();
        if (joinPreview.isNotEmpty) {
          return joinPreview;
        }
        return IsmChatStrings.memberJoinedTheGroup(
          senderName.isNotEmpty ? senderName : 'Someone',
        );
      case IsmChatCustomMessageType.deletedForMe:
      case IsmChatCustomMessageType.deletedForEveryone:
        return sentByMe
            ? IsmChatStrings.deletedMessage
            : IsmChatStrings.wasDeletedMessage;
      case IsmChatCustomMessageType.oneToOneCall:
        if (action == IsmChatActionEvents.meetingCreated.name) {
          return '${meetingType == 0 ? 'Voice' : 'Video'} call • In call';
        } else if (callDurations?.length == 2) {
          return '${meetingType == 0 ? 'Voice' : 'Video'} call';
        } else {
          return 'Missed ${meetingType == 0 ? 'voice' : 'video'} call';
        }
      case IsmChatCustomMessageType.link:
      case IsmChatCustomMessageType.forward:
      case IsmChatCustomMessageType.date:
      case IsmChatCustomMessageType.text:
      default:
        var isReacted = action == IsmChatActionEvents.reactionAdd.name;
        return reactionType?.isNotEmpty == true
            ? sentByMe
                ? 'You ${isReacted ? 'reacted' : 'removed'} ${reactionType?.reactionString} ${isReacted ? 'to' : 'from'} a message'
                : '$senderName ${isReacted ? 'reacted' : 'removed'} ${reactionType?.reactionString} ${isReacted ? 'to' : 'from'} a message'
            : body;
    }
  }

  /// Plain Text (code block) list preview: `Plain Text · 17 lines`.
  /// The block itself ([body]) is never shown in the list.
  String get _plainTextPreview =>
      IsmChatStrings.plainTextListPreview(ismChatPlainTextLineCount(body));

  /// Returns an icon widget based on the message custom type.
  Widget get icon {
    IconData? iconData;
    switch (customType) {
      case IsmChatCustomMessageType.plainText:
        iconData = Icons.code_rounded;
        break;
      // case IsmChatCustomMessageType.reply:
      //   iconData = Icons.reply_rounded;
      //   break;
      case IsmChatCustomMessageType.image:
        if (isStickerLastMessage) {
          iconData = Icons.emoji_emotions_outlined;
        } else if (isGifLastMessage) {
          iconData = Icons.gif_box_outlined;
        } else {
          iconData = Icons.image_rounded;
        }
        break;
      case IsmChatCustomMessageType.video:
        iconData = Icons.videocam_rounded;
        break;
      case IsmChatCustomMessageType.audio:
        iconData = Icons.audiotrack_rounded;
        break;
      case IsmChatCustomMessageType.file:
      case IsmChatCustomMessageType.multipleAttachments:
        iconData = Icons.description_rounded;
        break;
      case IsmChatCustomMessageType.location:
        iconData = Icons.location_on_rounded;
        break;
      case IsmChatCustomMessageType.block:
      case IsmChatCustomMessageType.unblock:
        iconData = Icons.block_rounded;
        break;
      case IsmChatCustomMessageType.conversationCreated:
        iconData = Icons.how_to_reg_rounded;
        break;
      case IsmChatCustomMessageType.addMember:
        iconData = Icons.waving_hand_rounded;
        break;
      case IsmChatCustomMessageType.memberLeave:
        iconData = Icons.directions_walk_rounded;
        break;
      case IsmChatCustomMessageType.memberJoin:
        iconData = Icons.join_inner_outlined;
        break;
      case IsmChatCustomMessageType.link:
        iconData = Icons.link_rounded;
        break;
      case IsmChatCustomMessageType.forward:
        iconData = Icons.shortcut_rounded;
        break;
      case IsmChatCustomMessageType.removeMember:
        iconData = Icons.group_remove_outlined;
        break;
      case IsmChatCustomMessageType.deletedForEveryone:
        iconData = Icons.remove_circle_outline_rounded;
        break;
      case IsmChatCustomMessageType.oneToOneCall:
        iconData = meetingType == 0
            ? sentByMe
                ? Icons.call_outlined
                : Icons.phone_callback_outlined
            : sentByMe
                ? Icons.video_call_outlined
                : Icons.missed_video_call_outlined;
        break;
      case IsmChatCustomMessageType.addAdmin:
      case IsmChatCustomMessageType.removeAdmin:
      case IsmChatCustomMessageType.deletedForMe:
      case IsmChatCustomMessageType.conversationImageUpdated:
      case IsmChatCustomMessageType.conversationTitleUpdated:
      case IsmChatCustomMessageType.conversationTypeUpdated:
      case IsmChatCustomMessageType.date:
      case IsmChatCustomMessageType.text:
      case IsmChatCustomMessageType.reply:
      default:
    }

    if (iconData != null) {
      final cardTheme = IsmChatConfig.chatTheme.chatListCardThemData;
      return Icon(
        iconData,
        size: cardTheme?.iconSize,
        // Match the preview text colour so the icon stays visible in any
        // host theme (e.g. dark mode).
        color: cardTheme?.subTitleTextStyle?.color ??
            cardTheme?.subTitleColor ??
            IsmChatColors.blackColor,
      );
    }
    return IsmChatDimens.box0;
  }
}

/// Call / meeting rows that share [meetingId] and merge into one chat bubble.
extension SdkCallBubbleMessage on IsmChatMessageModel {
  bool get isSdkCallBubbleMessage =>
      customType == IsmChatCustomMessageType.oneToOneCall ||
      customType == IsmChatCustomMessageType.audioCall ||
      customType == IsmChatCustomMessageType.videoCall ||
      customType == IsmChatCustomMessageType.groupCall;

  /// List key for one bubble per [meetingId]. Suffix live/connected/ended so
  /// keep-alive tiles cannot stay on "Ringing" after MQTT liveness changes.
  String get listWidgetKey {
    if (isSdkCallBubbleMessage && !meetingId.isNullOrEmpty) {
      final actionName = (action ?? '').trim();
      if (actionName.startsWith('meetingEnded') ||
          IsmChatCallMeetingLiveness.isEnded(meetingId)) {
        return 'call-$meetingId-ended';
      }
      if (IsmChatCallMeetingLiveness.isConnected(meetingId)) {
        return 'call-$meetingId-in';
      }
      if (IsmChatCallMeetingLiveness.isLive(meetingId)) {
        return 'call-$meetingId-ring';
      }
      return 'call-$meetingId';
    }
    if (messageId?.isNotEmpty == true) {
      return messageId!;
    }
    return 'sentAt-$sentAt';
  }
}

/// Group chat visibility for system rows (e.g. member leave banners).
extension MemberLeaveVisibility on IsmChatMessageModel {
  /// All members see center banners including [IsmChatCustomMessageType.memberLeave].
  bool isVisibleInGroupChat(IsmChatConversationModel? conversation) => true;
}

/// Centered group system row copy (chat banners and conversation list previews).
extension GroupSystemBannerText on IsmChatMessageModel {
  bool get _isLeaveSubjectCurrentUser {
    final candidates = <String>[
      userId ?? '',
      memberId ?? '',
      senderInfo?.userId ?? '',
    ].map((id) => id.trim()).where((id) => id.isNotEmpty);
    return candidates.any(isCurrentChatUser);
  }

  bool get isCurrentUserAmongAddedMembers {
    final membersList = members;
    if (membersList != null) {
      for (final member in membersList) {
        final id = member.userId.trim().isNotEmpty
            ? member.userId.trim()
            : (member.memberId?.trim() ?? '');
        if (id.isNotEmpty && isCurrentChatUser(id)) {
          return true;
        }
      }
    }
    final single = memberId?.trim() ?? '';
    return single.isNotEmpty && isCurrentChatUser(single);
  }

  String _resolvedAddedMemberLabel() {
    final fromList = members
            ?.map((e) => (e.memberName ?? e.userName).trim())
            .where((name) => name.isNotEmpty)
            .join(', ') ??
        '';
    if (fromList.isNotEmpty) {
      return fromList;
    }
    final single = (memberName ?? '').trim();
    if (single.isNotEmpty) {
      if (isCurrentUserAmongAddedMembers) {
        return IsmChatStrings.you;
      }
      return single;
    }
    return '';
  }

  String groupMemberLeaveBannerText() {
    if (_isLeaveSubjectCurrentUser) {
      return IsmChatStrings.youLeftTheGroup;
    }
    final name = (userName ?? '').trim().isNotEmpty
        ? (userName ?? '').trim()
        : (initiatorName ?? '').trim();
    if (name.isEmpty) {
      return IsmChatStrings.memberLeftTheGroup('Someone');
    }
    return IsmChatStrings.memberLeftTheGroup(name);
  }

  String groupMemberJoinBannerText() {
    final name = (userName ?? '').trim();
    if (name.isEmpty) {
      return '';
    }
    if (_isLeaveSubjectCurrentUser) {
      return IsmChatStrings.youJoinedTheGroup;
    }
    return IsmChatStrings.memberJoinedTheGroup(name);
  }

  String groupAddRemoveMemberBannerText({required bool isAdded}) {
    if (!isAdded) {
      final memberLabel = _resolvedAddedMemberLabel();
      return '${initiator} removed $memberLabel'.trim();
    }
    if (isCurrentUserAmongAddedMembers) {
      return IsmChatStrings.youWereAddedToGroupBy(initiator);
    }
    final memberLabel = _resolvedAddedMemberLabel();
    return IsmChatStrings.addedMembersToGroup(
      initiator: initiator,
      members: memberLabel,
    );
  }
}

/// Label inserted after `@` when picking someone from the mention list.
String mentionLabelForUser(UserDetails user) {
  final display = ismChatJoinNameParts([user.displayName]);
  if (display.isNotEmpty) return display;
  return ismChatJoinNameParts([user.userName]);
}

/// Whether [userId] is the signed-in chat user.
bool isCurrentChatUser(String userId) {
  final id = userId.trim();
  if (id.isEmpty) return false;
  return id == IsmChatConfig.communicationConfig.userConfig.userId.trim();
}

/// Same as [isCurrentChatUser] when chat config is initialized; otherwise false.
bool _isCurrentChatUserWhenConfigured(String userId) {
  try {
    return isCurrentChatUser(userId);
  } catch (_) {
    return false;
  }
}

bool _equalsIgnoreCase(String a, String b) =>
    a.toLowerCase() == b.toLowerCase();

/// End index in [body] (exclusive) if [name] matches text after `@` at [atIndex].
int? _mentionNameEndAfterAt(String body, int atIndex, String name) {
  if (atIndex >= body.length || body[atIndex] != '@') return null;
  var pos = atIndex + 1;
  final words = name.trim().split(RegExp(r'\s+'));
  if (words.isEmpty || words.first.isEmpty) return null;

  for (var wi = 0; wi < words.length; wi++) {
    if (wi > 0) {
      final wsStart = pos;
      while (pos < body.length && body[pos] == ' ') {
        pos++;
      }
      if (pos == wsStart) return null;
    }
    final word = words[wi];
    if (pos + word.length > body.length) return null;
    if (!_equalsIgnoreCase(body.substring(pos, pos + word.length), word)) {
      return null;
    }
    pos += word.length;
  }
  return pos;
}

/// End index in [body] (exclusive) after `@` when consuming [wordCount] words.
int? _mentionWordCountEndAfterAt(String body, int atIndex, int wordCount) {
  if (wordCount < 1 || atIndex >= body.length || body[atIndex] != '@') {
    return null;
  }
  var pos = atIndex + 1;
  for (var w = 0; w < wordCount; w++) {
    if (w > 0) {
      final wsStart = pos;
      while (pos < body.length && body[pos] == ' ') {
        pos++;
      }
      if (pos == wsStart) return null;
    }
    final wordStart = pos;
    while (pos < body.length && body[pos] != ' ') {
      pos++;
    }
    if (pos == wordStart) return null;
  }
  return pos;
}

List<String> _mentionNamesForUser(UserDetails user) {
  final seen = <String>{};
  final names = <String>[];

  void addName(String raw) {
    final name = raw.trim();
    if (name.isEmpty) return;
    final key = name.toLowerCase();
    if (!seen.add(key)) return;
    names.add(name);
  }

  // Composer inserts [mentionLabelForUser]; try that before userName/displayName.
  addName(mentionLabelForUser(user));
  addName(user.userName);
  addName(user.displayName);
  return names;
}

int _mentionLabelWordCount(UserDetails user) {
  final wc = user.wordCount ?? 0;
  if (wc >= 1) return wc;
  return mentionLabelForUser(user)
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .length;
}

/// Mention candidates for segment parsing (message body or reply snippets).
List<UserDetails> buildMentionLookupCandidates({
  List<UserDetails>? mentionedUsers,
}) {
  final seen = <String>{};
  final list = <UserDetails>[];

  void add(UserDetails user) {
    if (isCurrentChatUser(user.userId)) return;
    final key = user.userId.trim().isNotEmpty
        ? user.userId.trim()
        : '${user.memberId ?? ''}|${user.userName}';
    if (!seen.add(key)) return;
    list.add(
      user.userId.trim().isNotEmpty
          ? user
          : (user.memberId?.trim().isNotEmpty == true
              ? user.copyWith(userId: user.memberId!.trim())
              : user),
    );
  }

  for (final user in mentionedUsers ?? const <UserDetails>[]) {
    add(user);
  }
  if (IsmChatUtility.chatPageControllerRegistered) {
    for (final member in IsmChatUtility.chatPageController.groupMembers) {
      add(member);
    }
  }

  list.sort((a, b) {
    final la = mentionLabelForUser(a).length;
    final lb = mentionLabelForUser(b).length;
    return lb.compareTo(la);
  });
  return list;
}

/// Builds mention/link segments for arbitrary chat text.
///
/// [mentionCandidates] is used for legacy name matching and tap resolution.
/// When [authoritativeMentionedUsers] is non-empty, only those entries
/// (by [UserDetails.order] / [UserDetails.wordCount]) drive @ highlight spans.
///
/// [mentionEveryone] (the message's `mentionEveryone`) highlights `@Everyone`.
List<LocalMentionAndLinkData> ismChatMentionSegmentsForBody(
  String text,
  List<UserDetails> mentionCandidates, {
  List<UserDetails>? authoritativeMentionedUsers,
  bool mentionEveryone = false,
}) =>
    _buildMentionAndLinkSegments(
      text,
      mentionCandidates,
      authoritativeMentionedUsers: authoritativeMentionedUsers,
      mentionEveryone: mentionEveryone,
    );

/// True when [segmentAfterAt] (text after `@`) starts with [memberName].
bool mentionSegmentMatchesMemberName(
  String segmentAfterAt,
  String memberName,
) {
  final name = memberName.trim();
  if (name.isEmpty) return false;
  final padded = '@$segmentAfterAt';
  return _mentionNameEndAfterAt(padded, 0, name) != null;
}

/// Group member ids already picked in the composer for the current message.
///
/// Reuse when filtering [IsmChatPageController.mentionSuggestions] and when
/// building [IsmChatPageController.userMentionedList] on send.
Set<String> mentionUserIdsInComposerText(
  String composerText,
  List<UserDetails> groupMembers,
) {
  final segments = composerText.split('@').toList()
    ..removeWhere((e) => e.trim().isEmpty);
  final resolvedIds = <String>{};

  for (final seg in segments) {
    final trimmed = seg.trimLeft();
    outer:
    for (final member in groupMembers) {
      if (_isCurrentChatUserWhenConfigured(member.userId)) continue;
      final userName = member.userName.trim();
      if (userName.isEmpty) continue;

      final label = mentionLabelForUser(member);
      final displayName = member.displayName.trim();
      final matches = mentionSegmentMatchesMemberName(trimmed, label) ||
          (displayName.isNotEmpty &&
              mentionSegmentMatchesMemberName(trimmed, displayName)) ||
          mentionSegmentMatchesMemberName(trimmed, userName);
      if (matches) {
        final id = member.userId.trim();
        if (id.isNotEmpty) resolvedIds.add(id);
        break outer;
      }
    }
  }
  return resolvedIds;
}

/// User id of the `@Everyone` picker row (groups only).
///
/// It is offered like a member, so the picker, composer highlight and
/// [resolveComposerMentions] need nothing special. It is never sent as a user:
/// [ismChatMentionPayloadFields] turns it into the API's `mentionEveryone`.
const String kIsmChatEveryoneMentionId = '__everyone__';

/// Text inserted after `@` for an Everyone mention. Not translated: every
/// client (web, mobile) matches this exact word.
const String kIsmChatEveryoneMentionName = 'Everyone';

/// The `@Everyone` picker row.
UserDetails ismChatEveryoneMentionMember() => UserDetails(
      userProfileImageUrl: '',
      userName: kIsmChatEveryoneMentionName,
      userIdentifier: '',
      userId: kIsmChatEveryoneMentionId,
    );

/// True for the `@Everyone` row's user id.
bool isEveryoneMentionId(String? userId) =>
    userId?.trim() == kIsmChatEveryoneMentionId;

/// Splits wire `mentionedUsers` into real users and the `mentionEveryone`
/// flag. The `@Everyone` row travels with the other mentions (local echo,
/// pending queue) until a repository builds the request.
({List<Map<String, dynamic>> users, bool everyone}) splitEveryoneMention(
  List<Map<String, dynamic>>? mentionedUsers,
) {
  final users = <Map<String, dynamic>>[];
  var everyone = false;
  for (final user in mentionedUsers ?? const <Map<String, dynamic>>[]) {
    if (isEveryoneMentionId(user['userId']?.toString())) {
      everyone = true;
    } else {
      users.add(user);
    }
  }
  return (users: users, everyone: everyone);
}

/// Mention fields of a send payload: `mentionedUsers` without the `@Everyone`
/// row (left out when there is nobody else) and `mentionEveryone: true` when
/// it had that row. Spread into the payload map.
Map<String, dynamic> ismChatMentionPayloadFields(
  List<Map<String, dynamic>>? mentionedUsers,
) {
  final mentions = splitEveryoneMention(mentionedUsers);
  return <String, dynamic>{
    if (mentions.users.isNotEmpty) 'mentionedUsers': mentions.users,
    if (mentions.everyone) 'mentionEveryone': true,
  };
}

final RegExp _wordChar = RegExp(r'[\p{L}\p{N}_]', unicode: true);

/// End of `@Everyone` at [atIndex] in [text] (exclusive), or `null`. Ignores
/// case; `@Everyoneelse` does not count.
int? _everyoneMentionEndAt(String text, int atIndex) {
  if (text[atIndex] != '@' || !_isComposerMentionAt(text, atIndex)) {
    return null;
  }
  final end =
      _mentionNameEndAfterAt(text, atIndex, kIsmChatEveryoneMentionName);
  if (end == null) return null;
  if (end < text.length && _wordChar.hasMatch(text[end])) return null;
  return end;
}

/// Users who can be `@mentioned` in [conversation].
///
/// Group: `@Everyone` first (see [kIsmChatEveryoneMentionId]), then
/// [groupMembers], else the conversation's own members. One-to-one: the
/// opponent only. Self chats and broadcasts: nobody. The signed-in user is
/// never offered. Shared by the channel composer, media captions and the
/// thread composer; the [IsmChatFeature.mentionMember] check stays with the
/// caller.
List<UserDetails> mentionCandidatesForConversation(
  IsmChatConversationModel? conversation,
  List<UserDetails> groupMembers,
) {
  if (conversation == null ||
      conversation.isSelfChat ||
      conversation.customType == IsmChatStrings.broadcast) {
    return const <UserDetails>[];
  }
  if (conversation.isGroup == true) {
    final members = groupMembers.isNotEmpty
        ? groupMembers
        : (conversation.members ?? const <UserDetails>[]);
    final anyoneElse = members.any(
      (m) =>
          m.userId.trim().isNotEmpty &&
          !_isCurrentChatUserWhenConfigured(m.userId),
    );
    return anyoneElse
        ? <UserDetails>[ismChatEveryoneMentionMember(), ...members]
        : members;
  }
  final opponent = conversation.opponentDetails;
  if (opponent == null ||
      opponent.userId.trim().isEmpty ||
      _isCurrentChatUserWhenConfigured(opponent.userId)) {
    return const <UserDetails>[];
  }
  return <UserDetails>[opponent];
}

/// Mention picker suggestions for [composerText], or `null` to hide the list.
///
/// Shared by the channel composer and the thread composer: the list shows while
/// the last word contains `@`, filtered by the text after the last `@`, and
/// skips the signed-in user plus members already mentioned.
List<UserDetails>? mentionSuggestionsForComposer(
  String composerText,
  List<UserDetails> groupMembers,
) {
  if (!composerText.split(' ').last.contains('@')) return null;
  final query = composerText.split('@').last.toLowerCase();
  final alreadyMentioned =
      mentionUserIdsInComposerText(composerText, groupMembers);
  return groupMembers
      .where((e) => !_isCurrentChatUserWhenConfigured(e.userId))
      .where((e) => !alreadyMentioned.contains(e.userId.trim()))
      .where(
        (e) =>
            e.userName.toLowerCase().contains(query) ||
            mentionLabelForUser(e).toLowerCase().contains(query),
      )
      .toList();
}

/// Replaces the partial `@query` at the end of [composerText] with
/// `@[mentionLabel] ` (trailing space so the user can keep typing).
String insertMentionIntoComposerText(String composerText, String mentionLabel) {
  final parts = composerText.split('@');
  final remainingText = parts.sublist(0, parts.length - 1).join('@');
  return '$remainingText@$mentionLabel ';
}

/// Mention rows (`userId` / `wordCount` / `order`) for an outgoing [body].
///
/// Matches each `@` segment against [mentionLabelForUser],
/// [UserDetails.displayName] and [UserDetails.userName]; longest label wins so
/// "@Rasika Flutter User" beats a "@Rasika" alias. [MentionModel.wordCount]
/// follows the label inserted by the composer. Reuse for channel and thread sends.
List<MentionModel> resolveComposerMentions(
  String body,
  List<UserDetails> groupMembers,
) {
  final result = <MentionModel>[];
  final segments = body.split('@').toList()
    ..removeWhere((e) => e.trim().isEmpty);
  final seenUserIds = <String>{};

  final membersByLabelLength = List<UserDetails>.from(groupMembers)
    ..sort(
      (a, b) =>
          mentionLabelForUser(b).length.compareTo(mentionLabelForUser(a).length),
    );

  for (var mentionIndex = 0; mentionIndex < segments.length; mentionIndex++) {
    final seg = segments[mentionIndex].trimLeft();
    UserDetails? matchedMember;
    int? bestMatchEnd;

    for (final member in membersByLabelLength) {
      if (_isCurrentChatUserWhenConfigured(member.userId)) continue;
      final userName = member.userName.trim();
      if (userName.isEmpty) continue;

      final label = mentionLabelForUser(member);
      final displayName = member.displayName.trim();
      final matches = mentionSegmentMatchesMemberName(seg, label) ||
          (displayName.isNotEmpty &&
              mentionSegmentMatchesMemberName(seg, displayName)) ||
          mentionSegmentMatchesMemberName(seg, userName);
      if (!matches) continue;

      final matchEnd = longestMentionNameEndInBody('@$seg', 0, member);
      if (matchEnd == null || matchEnd <= 1) continue;
      if (bestMatchEnd == null || matchEnd > bestMatchEnd) {
        bestMatchEnd = matchEnd;
        matchedMember = member;
      }
    }

    if (matchedMember == null) continue;
    if (!seenUserIds.add(matchedMember.userId.trim())) continue;

    final wordCount = mentionLabelForUser(matchedMember)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    result.add(
      MentionModel(
        wordCount: wordCount,
        userId: matchedMember.userId,
        order: mentionIndex,
      ),
    );
  }
  return result;
}

/// [UserDetails] rows for a local echo so the sender sees highlighted mentions
/// before the server copy arrives. Skips ids not found in [groupMembers].
List<UserDetails> mentionedUserDetailsFor(
  List<MentionModel> mentions,
  List<UserDetails> groupMembers,
) {
  final out = <UserDetails>[];
  for (final e in mentions) {
    final member = groupMembers.firstWhereOrNull((m) => m.userId == e.userId);
    if (member == null) continue;
    out.add(
      UserDetails(
        userProfileImageUrl: member.profileUrl,
        userName: member.userName,
        userIdentifier: member.userIdentifier,
        userId: e.userId,
        online: false,
        lastSeen: 0,
        metaData: member.metaData,
        wordCount: e.wordCount,
        order: e.order,
      ),
    );
  }
  return out;
}

/// Mention span style used everywhere a mention is painted: message bubbles,
/// reply previews and the composer. Bold plus [IsmChatThemeData.mentionColor]
/// (set by the host app) on top of [base].
TextStyle ismChatMentionTextStyle(TextStyle base) => base.copyWith(
      fontWeight: FontWeight.bold,
      color: IsmChatConfig.chatTheme.mentionColor,
    );

/// `[start, end)` ranges of completed `@mentions` in composer [text].
///
/// Only names that match one of [members] count, so a half-typed `@Opp` is not
/// highlighted until the user picks (or fully types) a member. Longest name
/// wins when members share a prefix.
List<({int start, int end})> composerMentionRanges(
  String text,
  List<UserDetails> members,
) {
  final ranges = <({int start, int end})>[];
  if (members.isEmpty || !text.contains('@')) return ranges;
  var i = 0;
  while (i < text.length) {
    if (text[i] == '@' && _isComposerMentionAt(text, i)) {
      int? best;
      for (final member in members) {
        if (_isCurrentChatUserWhenConfigured(member.userId)) continue;
        final end = longestMentionNameEndInBody(text, i, member);
        if (end != null && (best == null || end > best)) best = end;
      }
      if (best != null && best > i + 1) {
        ranges.add((start: i, end: best));
        i = best;
        continue;
      }
    }
    i++;
  }
  return ranges;
}

/// `@` that starts a composer mention (not an email local-part).
bool _isComposerMentionAt(String text, int index) {
  if (index < 0 || index >= text.length || text[index] != '@') return false;
  if (index == 0) return true;
  final prev = text[index - 1];
  return prev == ' ' || prev == '\n' || prev == '\t';
}

/// True when [body] contains at least one composer-style `@mention`.
///
/// Reuse in thread rows and replies before full segment parsing is available.
bool messageBodyHasComposerMention(String body) {
  for (var i = 0; i < body.length; i++) {
    if (body[i] == '@' && _isComposerMentionAt(body, i)) return true;
  }
  return false;
}

/// Authoritative mention rows sorted by [UserDetails.order] (includes self).
///
/// Receiver bodies keep every `@` that was sent; dropping the signed-in user
/// desyncs slot indices and breaks highlight spans.
List<UserDetails> orderedMentionedUsersForParsing(List<UserDetails> users) {
  final seen = <String>{};
  final ordered = <UserDetails>[];
  for (final user in users) {
    final id = user.userId.trim();
    if (id.isEmpty || !seen.add(id)) continue;
    ordered.add(user);
  }
  ordered.sort((a, b) => (a.order ?? 0).compareTo(b.order ?? 0));
  return ordered;
}

/// Merges wire `mentionedUsers` (userId/wordCount/order) with [memberCandidates].
///
/// MQTT/API payloads often omit display names; group members supply labels for
/// matching while preserving server [UserDetails.wordCount] and [UserDetails.order].
List<UserDetails> enrichMentionedUsersFromMembers(
  List<UserDetails> mentionedUsers,
  List<UserDetails> memberCandidates,
) {
  if (mentionedUsers.isEmpty) return const [];

  final byId = <String, UserDetails>{};
  for (final member in memberCandidates) {
    final id = member.userId.trim();
    if (id.isNotEmpty) byId[id] = member;
    final memberId = member.memberId?.trim() ?? '';
    if (memberId.isNotEmpty) byId.putIfAbsent(memberId, () => member);
  }

  return mentionedUsers.map((wire) {
    final id = wire.userId.trim();
    final member = id.isNotEmpty ? byId[id] : null;
    if (member == null) return wire;
    final apiWords = wire.wordCount ?? 0;
    final labelWords = _mentionLabelWordCount(member);
    final mergedWordCount = apiWords >= 1
        ? (labelWords > apiWords ? labelWords : apiWords)
        : member.wordCount;
    return member.copyWith(
      order: wire.order ?? member.order,
      wordCount: mergedWordCount,
    );
  }).toList();
}

/// Longest display/user-name match at `@` in [body] (exclusive end index).
///
/// Reuse in send-path mention resolution when multiple members share a prefix.
int? longestMentionNameEndInBody(String body, int atIndex, UserDetails user) {
  int? best;
  for (final name in _mentionNamesForUser(user)) {
    final end = _mentionNameEndAfterAt(body, atIndex, name);
    if (end != null && (best == null || end > best)) best = end;
  }
  return best;
}

/// Fallback `@` token through the next whitespace (phones, handles, masked ids).
int? _mentionHandleEndAfterAt(String body, int atIndex) {
  if (atIndex >= body.length || body[atIndex] != '@') return null;
  var pos = atIndex + 1;
  while (pos < body.length && body[pos] != ' ' && body[pos] != '\n') {
    pos++;
  }
  return pos > atIndex + 1 ? pos : null;
}

int? _mentionWordCountSpanEnd(
  String text,
  int atIndex,
  UserDetails user,
  int wordCount, {
  bool trustAuthoritativeWordCount = false,
}) {
  if (wordCount < 1) return null;

  final label = mentionLabelForUser(user);

  // Receiver wire rows (userId/wordCount/order only): trust API word span length.
  if (trustAuthoritativeWordCount && label.isEmpty) {
    return _mentionWordCountEndAfterAt(text, atIndex, wordCount);
  }
  final words = label.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) {
    return _mentionWordCountEndAfterAt(text, atIndex, wordCount);
  }
  // Do not consume [wordCount] words unless the inserted label's first token matches.
  if (_mentionNameEndAfterAt(text, atIndex, words.first) == null) {
    return null;
  }
  return _mentionWordCountEndAfterAt(text, atIndex, wordCount);
}

/// Mention span end for one [user] at `@` in [text], preferring full name match.
int? _mentionEndForUser(
  String text,
  int atIndex,
  UserDetails user, {
  bool trustAuthoritativeWordCount = false,
}) {
  if (!_isComposerMentionAt(text, atIndex)) return null;

  final bestNameEnd = longestMentionNameEndInBody(text, atIndex, user);

  final apiWordCount = user.wordCount ?? 0;
  final wordCount =
      apiWordCount >= 1 ? apiWordCount : _mentionLabelWordCount(user);
  final wordCountEnd = _mentionWordCountSpanEnd(
    text,
    atIndex,
    user,
    wordCount,
    trustAuthoritativeWordCount: trustAuthoritativeWordCount,
  );

  int? best;
  void consider(int? end) {
    if (end != null && end > atIndex + 1 && (best == null || end > best!)) {
      best = end;
    }
  }

  consider(bestNameEnd);
  consider(wordCountEnd);
  return best;
}

/// Links, phone numbers and emails inside message text (not mentions).
final RegExp _nonMentionLink = RegExp(
  r'\bhttps?:\/\/\S+\b|\bwww\.\S+\b|\b\d{9,13}\b|\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b',
  caseSensitive: false,
);

List<LocalMentionAndLinkData> _buildMentionAndLinkSegments(
  String text,
  List<UserDetails> allMentionCandidates, {
  List<UserDetails>? authoritativeMentionedUsers,
  bool mentionEveryone = false,
}) {
  // `@Everyone` is matched on its own below and takes no slot: the server
  // sends a flag for it, not a `mentionedUsers` row with an order.
  final mentionCandidates = allMentionCandidates
      .where((u) => !isEveryoneMentionId(u.userId))
      .toList();
  final highlightEveryone = mentionEveryone ||
      (authoritativeMentionedUsers ?? const <UserDetails>[])
          .any((u) => isEveryoneMentionId(u.userId));
  // Match once and index by start. `hasLinkAt` used to re-scan the whole
  // text for every character (quadratic), several times per bubble build.
  final linkMatchByStart = <int, RegExpMatch>{
    for (final match in _nonMentionLink.allMatches(text)) match.start: match,
  };
  bool hasLinkAt(int index) => linkMatchByStart.containsKey(index);

  final rawAuthoritative =
      (authoritativeMentionedUsers ?? const <UserDetails>[])
          .where((u) => !isEveryoneMentionId(u.userId))
          .toList();
  final authoritative = rawAuthoritative.isEmpty
      ? const <UserDetails>[]
      : orderedMentionedUsersForParsing(
          enrichMentionedUsersFromMembers(
            rawAuthoritative,
            mentionCandidates,
          ),
        );
  final useAuthoritativeMentions = authoritative.isNotEmpty;

  final legacyOrderedMentionUsers = <UserDetails>[];
  if (!useAuthoritativeMentions) {
    final orderedSeen = <String>{};
    for (final user in mentionCandidates) {
      if ((user.wordCount ?? 0) < 1) continue;
      final id = user.userId.trim();
      if (id.isEmpty || !orderedSeen.add(id)) continue;
      legacyOrderedMentionUsers.add(user);
    }
    legacyOrderedMentionUsers.sort(
      (a, b) => (a.order ?? 0).compareTo(b.order ?? 0),
    );
  }

  int? mentionEndAt(int index) {
    if (!_isComposerMentionAt(text, index)) return null;
    int? best;
    for (final user in mentionCandidates) {
      for (final name in _mentionNamesForUser(user)) {
        final end = _mentionNameEndAfterAt(text, index, name);
        if (end != null && (best == null || end > best)) best = end;
      }
      final label = mentionLabelForUser(user);
      final firstWord =
          label.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).firstOrNull;
      if (firstWord != null &&
          _mentionNameEndAfterAt(text, index, firstWord) != null) {
        final wordCount = _mentionLabelWordCount(user);
        if (wordCount >= 1) {
          final end = _mentionWordCountEndAfterAt(text, index, wordCount);
          if (end != null && (best == null || end > best)) best = end;
        }
      }
    }
    return best;
  }

  bool isSelfMentionSpan(int start, int endExclusive) {
    if (!IsmChatUtility.chatPageControllerRegistered) return false;
    final currentId =
        IsmChatConfig.communicationConfig.userConfig.userId.trim();
    if (currentId.isEmpty) return false;
    for (final member in IsmChatUtility.chatPageController.groupMembers) {
      if (member.userId.trim() != currentId) continue;
      for (final name in _mentionNamesForUser(member)) {
        if (_mentionNameEndAfterAt(text, start, name) == endExclusive) {
          return true;
        }
      }
    }
    return false;
  }

  final segments = <LocalMentionAndLinkData>[];
  var i = 0;
  var mentionSlotIndex = 0;
  while (i < text.length) {
    final everyoneEnd =
        highlightEveryone ? _everyoneMentionEndAt(text, i) : null;
    if (everyoneEnd != null) {
      segments.add(
        LocalMentionAndLinkData(
          text: text.substring(i, everyoneEnd),
          isLink: true,
          isMention: true,
        ),
      );
      i = everyoneEnd;
      continue;
    }
    if (text[i] == '@' && _isComposerMentionAt(text, i)) {
      int? end;
      // False when [end] is only the end of an `@word` that matched nobody.
      var isMention = true;

      if (useAuthoritativeMentions && mentionSlotIndex < authoritative.length) {
        end = _mentionEndForUser(
          text,
          i,
          authoritative[mentionSlotIndex],
          trustAuthoritativeWordCount: true,
        );
        if (end == null || end <= i + 1) {
          end = mentionEndAt(i);
        }
      } else if (useAuthoritativeMentions) {
        // More `@` in body than [mentionedUsers] entries (e.g. extra handles).
        end = mentionEndAt(i);
        if (end == null || end <= i + 1) {
          end = _mentionHandleEndAfterAt(text, i);
          isMention = false;
        }
      } else if (!useAuthoritativeMentions) {
        end = mentionEndAt(i);

        // When name matching fails, use n-th legacy mention entry (by [order]).
        if ((end == null || end <= i + 1) &&
            mentionSlotIndex < legacyOrderedMentionUsers.length) {
          final user = legacyOrderedMentionUsers[mentionSlotIndex];
          end = _mentionEndForUser(text, i, user);
        }
        if (end == null || end <= i + 1) {
          end = _mentionHandleEndAfterAt(text, i);
          isMention = false;
        }
      }

      final suppressSelfHighlight = end != null &&
          !useAuthoritativeMentions &&
          isSelfMentionSpan(i, end);
      if (end != null && end > i + 1 && !suppressSelfHighlight) {
        segments.add(
          LocalMentionAndLinkData(
            text: text.substring(i, end),
            isLink: true,
            isMention: isMention,
          ),
        );
        if (useAuthoritativeMentions ||
            mentionSlotIndex < legacyOrderedMentionUsers.length) {
          mentionSlotIndex++;
        }
        i = end;
        continue;
      }

      final allowHandleFallback = !useAuthoritativeMentions ||
          mentionSlotIndex >= authoritative.length;
      if (allowHandleFallback) {
        final tokenEnd = _mentionHandleEndAfterAt(text, i);
        final suppressSelf = tokenEnd != null &&
            !useAuthoritativeMentions &&
            isSelfMentionSpan(i, tokenEnd);
        if (tokenEnd != null && !suppressSelf) {
          segments.add(
            LocalMentionAndLinkData(
              text: text.substring(i, tokenEnd),
              isLink: true,
            ),
          );
          if (useAuthoritativeMentions) mentionSlotIndex++;
          i = tokenEnd;
          continue;
        }
      }
    }

    final linkAtI = linkMatchByStart[i];
    if (linkAtI != null) {
      segments.add(
        LocalMentionAndLinkData(
          text: linkAtI.group(0)!,
          isLink: true,
        ),
      );
      i = linkAtI.end;
      continue;
    }

    var j = i + 1;
    while (j < text.length) {
      if (text[j] == '@' || hasLinkAt(j)) break;
      j++;
    }
    segments.add(
      LocalMentionAndLinkData(
        text: text.substring(i, j),
        isLink: false,
      ),
    );
    i = j;
  }
  return segments;
}

/// Extension for IsmChatMessageModel to get mention list, focus menu, and styling.
extension MentionMessage on IsmChatMessageModel {
  List<UserDetails> _mentionLookupCandidates() =>
      buildMentionLookupCandidates(mentionedUsers: mentionedUsers);

  /// Segments for [bodyText] using this message's [mentionedUsers] plus group members.
  List<LocalMentionAndLinkData> mentionListForBody(String bodyText) {
    try {
      if (bodyText.isEmpty) return [];
      return ismChatMentionSegmentsForBody(
        bodyText,
        _mentionLookupCandidates(),
        authoritativeMentionedUsers: mentionedUsers,
        mentionEveryone: mentionEveryone == true,
      );
    } catch (e, st) {
      IsmChatLog.error(e, st);
      return [];
    }
  }

  /// Segments when only [bodyText] and optional [mentionedUsers] are known (e.g. reply).
  static List<LocalMentionAndLinkData> mentionSegmentsForReplyBody(
    String bodyText, {
    List<UserDetails>? mentionedUsers,
  }) {
    try {
      if (bodyText.isEmpty) return [];
      return ismChatMentionSegmentsForBody(
        bodyText,
        buildMentionLookupCandidates(mentionedUsers: mentionedUsers),
        authoritativeMentionedUsers: mentionedUsers,
        // Only the text is known here. In a group a written `@Everyone` is
        // always the Everyone mention (the composer resolves it when typed).
        mentionEveryone: IsmChatUtility.chatPageControllerRegistered &&
            (IsmChatUtility.chatPageController.conversation?.isGroup ?? false),
      );
    } catch (e, st) {
      IsmChatLog.error(e, st);
      return [];
    }
  }

  /// Extracts mentions and links from the message body.
  List<LocalMentionAndLinkData> get mentionList {
    try {
      if (body.isEmpty) return [];
      return _buildMentionAndLinkSegments(
        body,
        _mentionLookupCandidates(),
        authoritativeMentionedUsers: mentionedUsers,
        mentionEveryone: mentionEveryone == true,
      );
    } catch (e, st) {
      IsmChatLog.error(e, st);
      return [];
    }
  }

  /// Resolves a mentioned member for an @-segment handle (text after `@`).
  ///
  /// Uses [mentionedUsers] when present, then [IsmChatPageController.groupMembers]
  /// with the same prefix rules as [IsmChatPageContactGroupOperationsMixin.getMentionedUserList].
  ///
  /// `@Everyone` is nobody's profile, so it resolves to `null` (no tap action).
  UserDetails? resolveMentionedUser(String mentionHandle) {
    final handle = mentionHandle.trim();
    if (handle.isEmpty) return null;
    if (_equalsIgnoreCase(handle, kIsmChatEveryoneMentionName) &&
        (mentionEveryone == true ||
            (mentionedUsers ?? const <UserDetails>[])
                .any((u) => isEveryoneMentionId(u.userId)))) {
      return null;
    }

    bool matchesUser(String query, UserDetails user) {
      final q = query.toLowerCase();
      final userName = user.userName.trim().toLowerCase();
      if (userName.isEmpty) return false;
      if (userName == q || userName.startsWith('$q ')) return true;
      if (userName.split(' ').first == q) return true;
      if (userName.contains(q)) return true;
      final firstName = user.metaData?.firstName?.trim().toLowerCase() ?? '';
      if (firstName.isNotEmpty && (firstName == q || firstName.startsWith(q))) {
        return true;
      }
      return false;
    }

    for (final user in mentionedUsers ?? const <UserDetails>[]) {
      if (matchesUser(handle, user)) {
        final resolved = _userDetailsWithResolvedId(user);
        if (isCurrentChatUser(resolved.userId)) return null;
        return resolved;
      }
    }

    if (!IsmChatUtility.chatPageControllerRegistered) return null;
    final members = IsmChatUtility.chatPageController.groupMembers;
    for (final member in members) {
      if (isCurrentChatUser(member.userId)) continue;
      final userName = member.userName.trim();
      if (userName.isEmpty) continue;
      final firstWordLen = userName.split(' ').first.length;
      if (firstWordLen == handle.length &&
          userName.toLowerCase().contains(
                handle.substring(0, firstWordLen).toLowerCase(),
              )) {
        return _userDetailsWithResolvedId(member);
      }
      if (mentionSegmentMatchesMemberName(handle, userName)) {
        return _userDetailsWithResolvedId(member);
      }
      final display = member.displayName.trim();
      if (display.isNotEmpty &&
          mentionSegmentMatchesMemberName(handle, display)) {
        return _userDetailsWithResolvedId(member);
      }
    }
    for (final member in members) {
      if (isCurrentChatUser(member.userId)) continue;
      if (matchesUser(handle, member)) {
        return _userDetailsWithResolvedId(member);
      }
    }
    return null;
  }

  UserDetails _userDetailsWithResolvedId(UserDetails user) {
    if (user.userId.trim().isNotEmpty) return user;
    final memberId = user.memberId?.trim() ?? '';
    if (memberId.isEmpty) return user;
    return user.copyWith(userId: memberId);
  }

  /// Whether [body] includes a parseable http/https/www URL (not phone/email/@mention).
  ///
  /// Used with [IsmChatPageProperties.textMessageWithLinkBuilder]: the SDK only
  /// asks the host app for custom UI when this is true; otherwise default text UI is shown.
  bool get hasValidWebLink {
    for (final segment in mentionList) {
      if (!segment.isLink) continue;
      final text = segment.text.trim();
      final lowerText = text.toLowerCase();
      if (!lowerText.startsWith('http') && !lowerText.startsWith('www')) {
        continue;
      }
      final uri = Uri.tryParse(text.convertToValidUrl);
      if (uri != null && uri.host.isNotEmpty) return true;
    }
    return false;
  }

  /// Host-app bubble when `customType` is text and [hasValidWebLink] is true.
  ///
  /// Replaces the entire SDK [MessageBubble] (no default background, RichText, or
  /// inner time row). Return `null` to use the normal text bubble.
  Widget? buildCustomLinkBubble(BuildContext context) {
    final type = customType;
    if (type != IsmChatCustomMessageType.text &&
        type != IsmChatCustomMessageType.bulkAction) {
      return null;
    }
    if (!hasValidWebLink) return null;
    return IsmChatProperties.chatPageProperties.textMessageWithLinkBuilder
        ?.call(context, this);
  }

  /// First http/https/www URL in [body], or `null` if [hasValidWebLink] is false.
  String? get firstValidWebLink {
    for (final segment in mentionList) {
      if (!segment.isLink) continue;
      final text = segment.text.trim();
      final lowerText = text.toLowerCase();
      if (!lowerText.startsWith('http') && !lowerText.startsWith('www')) {
        continue;
      }
      final uri = Uri.tryParse(text.convertToValidUrl);
      if (uri != null && uri.host.isNotEmpty) return text;
    }
    return null;
  }

  /// Whether **Edit** may appear in the long-press focus menu.
  ///
  /// Gated by [IsmChatFeature.edit], sender-only, plain text, non-broadcast,
  /// non-deleted, persisted `messageId`, and [IsmChatConstants.editMessageMaxAge].
  /// Reuse in tests and MQTT — do not duplicate rules in views.
  bool get canShowEditInFocusMenu {
    if (!IsmChatProperties.chatPageProperties.features
        .contains(IsmChatFeature.edit)) {
      return false;
    }
    if (!sentByMe) return false;
    if (customType == IsmChatCustomMessageType.deletedForEveryone) return false;
    const captionEditableTypes = {
      IsmChatCustomMessageType.image,
      IsmChatCustomMessageType.video,
      IsmChatCustomMessageType.file,
    };
    if (customType != IsmChatCustomMessageType.text &&
        !captionEditableTypes.contains(customType)) {
      return false;
    }
    if (metaData?.isBroadCastMessage == true) return false;
    if (IsmChatUtility.chatPageControllerRegistered &&
        IsmChatUtility.chatPageController.isBroadcast) {
      return false;
    }
    final id = messageId?.trim() ?? '';
    if (id.isEmpty) return false;
    final ageMs = DateTime.now().millisecondsSinceEpoch - sentAt;
    if (ageMs > IsmChatConstants.editMessageMaxAge.inMilliseconds) {
      return false;
    }
    return true;
  }

  /// Own, persisted, non-deleted rows that the server can delete for everyone.
  ///
  /// Reuse in multi-select delete UI, [IsmChatPageViewModel.deleteMessageForEveryone],
  /// and tests — keep rules in one place.
  bool get isEligibleForDeleteForEveryone =>
      sentByMe &&
      customType != IsmChatCustomMessageType.deletedForEveryone &&
      (messageId ?? '').trim().isNotEmpty;

  /// Own or received, on the server, not deleted and not a status row.
  bool get isEligibleForMarkUnread =>
      (messageId ?? '').trim().isNotEmpty &&
      !IsmChatMessageModel.isGroupSystemActorCustomType(customType) &&
      !const [
        IsmChatCustomMessageType.date,
        IsmChatCustomMessageType.block,
        IsmChatCustomMessageType.unblock,
        IsmChatCustomMessageType.conversationCreated,
        IsmChatCustomMessageType.deletedForMe,
        IsmChatCustomMessageType.deletedForEveryone,
      ].contains(customType);

  /// Whether **Mark as unread** may appear in the long-press focus menu.
  /// Channel only: not in broadcasts or the thread panel.
  bool get canShowMarkUnreadInFocusMenu =>
      IsmChatMarkUnreadCoordinator.isEnabled &&
      isEligibleForMarkUnread &&
      metaData?.isBroadCastMessage != true &&
      !(IsmChatUtility.chatPageControllerRegistered &&
          IsmChatUtility.chatPageController.isBroadcast) &&
      !IsmChatThreadCoordinator.isMessageInOpenThreadPanel(this);

  /// True when this message is in the open chat and the signed-in user has
  /// left or been removed from that group, so Reply / Reply in thread are off.
  ///
  /// Same signal as the chat page composer banner: the page's
  /// `isActionAllowed` flag or [IsmChatConversationModel.isCurrentUserOutOfGroup].
  bool get isInReadOnlyGroupChat {
    if (!IsmChatUtility.chatPageControllerRegistered) return false;
    final page = IsmChatUtility.chatPageController;
    final conversation = page.conversation;
    if (conversation == null || conversation.isGroup != true) return false;
    final id = conversationId?.trim() ?? '';
    if (id.isNotEmpty && id != conversation.conversationId) return false;
    return page.isActionAllowed || conversation.isCurrentUserOutOfGroup;
  }

  /// Returns a list of focus menu types available for this message.
  List<IsmChatFocusMenuType> get focusMenuList {
    // Select is not a menu item: Forward / Delete start multi-select
    // (WhatsApp style, see IsmChatPageController.onMenuItemSelected).
    var menu = [...IsmChatFocusMenuType.values]
      // ignore: deprecated_member_use_from_same_package
      ..remove(IsmChatFocusMenuType.selectMessage);
    if (!sentByMe) {
      menu.remove(IsmChatFocusMenuType.info);
    }
    if ([
      IsmChatCustomMessageType.video,
      IsmChatCustomMessageType.image,
      IsmChatCustomMessageType.audio,
      IsmChatCustomMessageType.file,
      IsmChatCustomMessageType.multipleAttachments,
    ].contains(customType)) {
      menu.remove(IsmChatFocusMenuType.copy);
    }
    if (!IsmChatProperties.chatPageProperties.features
        .contains(IsmChatFeature.reply)) {
      menu.remove(IsmChatFocusMenuType.reply);
    }
    if (!IsmChatProperties.chatPageProperties.features
        .contains(IsmChatFeature.forward)) {
      menu.remove(IsmChatFocusMenuType.forward);
    }
    if (IsmChatUtility.chatPageControllerRegistered &&
        IsmChatUtility.chatPageController.isBroadcast) {
      menu.removeWhere((e) => [
            IsmChatFocusMenuType.info,
            IsmChatFocusMenuType.delete,
            IsmChatFocusMenuType.reply,
          ].contains(e));
    }
    if (!IsmChatProperties.chatPageProperties.features
        .contains(IsmChatFeature.copyMessage)) {
      menu.remove(IsmChatFocusMenuType.copy);
    }
    if (!IsmChatProperties.chatPageProperties.features
        .contains(IsmChatFeature.deleteMessage)) {
      menu.remove(IsmChatFocusMenuType.delete);
    }
    // Long-press Save — disabled; media preview / app bars still expose Save.
    menu.remove(IsmChatFocusMenuType.save);
    // if (![
    //   IsmChatCustomMessageType.audio,
    //   IsmChatCustomMessageType.image,
    //   IsmChatCustomMessageType.video,
    //   IsmChatCustomMessageType.file,
    //   IsmChatCustomMessageType.multipleAttachments,
    // ].contains(customType)) {
    //   menu.remove(IsmChatFocusMenuType.save);
    // }
    // if (!IsmChatProperties.chatPageProperties.features
    //     .contains(IsmChatFeature.mediaDownload)) {
    //   menu.remove(IsmChatFocusMenuType.save);
    // }
    // if (isGifOrStickerMessage) {
    //   menu.remove(IsmChatFocusMenuType.save);
    // }

    if (!(IsmChatProperties.chatPageProperties.canReplayMessage?.call(this) ??
        true)) {
      menu.remove(IsmChatFocusMenuType.reply);
    }

    // Left / removed from the group (kept in the list): read-only, no replies.
    if (isInReadOnlyGroupChat) {
      menu
        ..remove(IsmChatFocusMenuType.reply)
        ..remove(IsmChatFocusMenuType.replyInThread);
    }

    // Slack-style threads: channel timeline only — not inside [IsmChatThreadView].
    if (!IsmChatThreadCoordinator.shouldShowReplyInThreadFocusMenu(this)) {
      menu.remove(IsmChatFocusMenuType.replyInThread);
    }
    if (!IsmChatThreadCoordinator.shouldShowReplyFocusMenu(this)) {
      menu.remove(IsmChatFocusMenuType.reply);
    }

    if (!canShowEditInFocusMenu) {
      menu.remove(IsmChatFocusMenuType.edit);
    }
    if (!canShowMarkUnreadInFocusMenu) {
      menu.remove(IsmChatFocusMenuType.markUnread);
    }

    return menu;
  }

  // ------------------------------ threads ------------------------------
  // [isThreadReply] / [isThreadOnlyReply] / [threadId] / [threadReplyCount]
  // classify the message itself and work regardless of the feature flag.
  // [showThreadFooter] is the UI gate and is always false while
  // [IsmChatConfig.threadsEnabled] is off.

  /// Whether this message is a reply that belongs to a thread
  /// ([IsmChatThreadCoordinator.isThreadReply]).
  bool get isThreadReply => IsmChatThreadCoordinator.isThreadReply(this);

  /// Whether this is a thread reply that was not also posted to the channel.
  bool get isThreadOnlyReply =>
      IsmChatThreadCoordinator.isThreadOnlyReply(this);

  /// Thread reply also posted on the channel timeline ("also send to channel").
  bool get isAlsoSentThreadReply =>
      IsmChatThreadCoordinator.isAlsoSentThreadReply(this);

  /// Whether **replied to a thread: …** should show above the channel bubble.
  bool get showChannelThreadContext =>
      IsmChatThreadCoordinator.shouldShowChannelThreadContext(this);

  /// Localized focus-menu label; **View thread** on also-sent thread replies.
  String focusMenuLabel(IsmChatFocusMenuType type) {
    if (type == IsmChatFocusMenuType.replyInThread &&
        IsmChatThreadCoordinator.shouldUseViewThreadMenuLabel(this)) {
      return IsmChatStrings.viewThread;
    }
    return type.label;
  }

  /// Thread this message belongs to: its `threadRootId`, or its own id when it
  /// is the root. Empty when neither is known.
  String get threadId => IsmChatThreadCoordinator.threadIdOf(this);

  /// Replies in the thread this message roots (`0` when none / unknown).
  int get threadReplyCount => IsmChatThreadCoordinator.replyCountOf(this);

  /// Whether the "N replies" footer should be shown under this message.
  bool get showThreadFooter => IsmChatThreadCoordinator.shouldShowFooter(this);

  /// Returns the text style for the message based on sender.
  TextStyle get style {
    var theme = IsmChatConfig.chatTheme.chatPageTheme;
    if (sentByMe) {
      return (theme?.selfMessageTheme?.textStyle ?? IsmChatStyles.w500White14)
          .copyWith(
        color: theme?.selfMessageTheme?.textColor,
      );
    }
    return (theme?.opponentMessageTheme?.textStyle ?? IsmChatStyles.w500Black14)
        .copyWith(
      color: theme?.opponentMessageTheme?.textColor,
    );
  }

  /// Sender name shown above opponent bubbles in group chats.
  /// Uses [IsmChatMessageTheme.userNameTextStyle] when set; otherwise SDK default.
  TextStyle get senderNameTextStyle {
    final opponentTheme =
        IsmChatConfig.chatTheme.chatPageTheme?.opponentMessageTheme;
    if (opponentTheme?.userNameTextStyle != null) {
      return opponentTheme!.userNameTextStyle!;
    }
    return IsmChatStyles.w400Black10.copyWith(
      color: IsmChatConfig.isChatDarkMode
          ? IsmChatColors.whiteColor
          : IsmChatColors.blackColor,
    );
  }

  /// **replied to a thread: …** above the bubble (not on the bubble fill).
  ///
  /// Uses timeline metadata colors so self messages do not inherit in-bubble
  /// white text, which is unreadable on the chat background. Caption size
  /// (12), smaller than the bubble text, so it reads as a label for the bubble.
  TextStyle get channelThreadContextStyle {
    final fontSize = IsmChatDimens.twelve;
    if (sentByMe) {
      return TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w400,
        color: IsmChatConfig.isChatDarkMode
            ? IsmChatColors.greyColorLight
            : IsmChatColors.greyColor,
      );
    }
    return senderNameTextStyle.copyWith(
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
    );
  }

  /// Parent file name / snippet — bold, primary accent (still readable on bg).
  TextStyle get channelThreadContextSubjectStyle =>
      channelThreadContextStyle.copyWith(
        fontWeight: FontWeight.w600,
        color: IsmChatConfig.chatTheme.primaryColor ??
            channelThreadContextStyle.color,
      );

  /// File name row in [IsmChatFileMessage] and document tiles in multi-attach.
  ///
  /// Same as text bubbles: [IsmChatMessageTheme.textStyle] + [textColor] from
  /// [IsmChatPageTheme.selfMessageTheme] / [opponentMessageTheme].
  TextStyle get fileAttachmentNameStyle => style;

  /// Size and type line under the file name in `IsmChatFileMessage`
  /// (`186 KB • PDF`): the bubble text style, smaller, at 70% opacity.
  TextStyle get fileAttachmentMetaStyle => style.copyWith(
        fontSize: (style.fontSize ?? 14) - 2,
        fontWeight: FontWeight.w400,
        color: _forwardedColor,
      );

  /// Fill of the document card in `IsmChatFileMessage`: the bubble text color
  /// at low opacity, so the card reads as an inset on any bubble theme.
  Color get fileAttachmentInsetColor =>
      (style.color ?? textColor)!.withValues(alpha: 0.08);

  /// "Forwarded" label style derived from the message text color at 70% opacity.
  TextStyle get forwardedTextStyle => style.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: _forwardedColor,
      );

  /// Icon color beside the forwarded label (message text color at 70% opacity).
  Color get forwardedIconColor => _forwardedColor;

  Color get _forwardedColor =>
      (style.color ?? textColor)!.withValues(alpha: 0.7);

  /// Returns the read more text style for the message.
  TextStyle get readTextStyle {
    var theme = IsmChatConfig.chatTheme.chatPageTheme;
    if (sentByMe) {
      return theme?.selfMessageTheme?.readMoreTextStyle ??
          IsmChatStyles.w500White14;
    }
    return theme?.opponentMessageTheme?.readMoreTextStyle ??
        IsmChatStyles.w500Black14;
  }

  /// Returns the time text style for the message.
  TextStyle get timeStyle {
    var theme = IsmChatConfig.chatTheme.chatPageTheme;
    if (sentByMe) {
      return theme?.selfMessageTheme?.timeStyle ??
          style.copyWith(fontSize: (style.fontSize ?? 0) - 5);
    }
    return theme?.opponentMessageTheme?.timeStyle ??
        style.copyWith(fontSize: (style.fontSize ?? 0) - 5);
  }

  /// Returns the text color for the message.
  Color? get textColor {
    var theme = IsmChatConfig.chatTheme.chatPageTheme;
    if (sentByMe) {
      return theme?.selfMessageTheme?.textColor ?? IsmChatColors.whiteColor;
    }
    return theme?.opponentMessageTheme?.textColor ?? IsmChatColors.blackColor;
  }

  /// Returns the background color for the message.
  Color? get backgroundColor {
    var theme = IsmChatConfig.chatTheme.chatPageTheme;
    if (sentByMe) {
      return theme?.selfMessageTheme?.backgroundColor ??
          IsmChatConfig.chatTheme.primaryColor;
    }
    return theme?.opponentMessageTheme?.backgroundColor ??
        IsmChatConfig.chatTheme.backgroundColor;
  }

  /// Returns the gradient for the message (if any).
  Gradient? get gradient {
    var theme = IsmChatConfig.chatTheme.chatPageTheme;
    if (sentByMe) {
      return theme?.selfMessageTheme?.gradient;
    }
    return theme?.opponentMessageTheme?.gradient;
  }

  /// Returns the border color for the message.
  Color? get borderColor {
    var theme = IsmChatConfig.chatTheme.chatPageTheme;
    if (sentByMe) {
      return theme?.selfMessageTheme?.borderColor ??
          IsmChatConfig.chatTheme.primaryColor;
    }
    return theme?.opponentMessageTheme?.borderColor ??
        IsmChatConfig.chatTheme.backgroundColor;
  }

  /// Returns a unique key for the message based on timestamp.
  String get key {
    final key = metaData?.messageSentAt ?? sentAt;
    final mapKey = key != 0 ? key : sentAt;
    return '$mapKey';
  }

  /// Batch id for multi-select gallery sends (`customMetaData.mediaBatchId`).
  int? get mediaBatchId {
    final raw = metaData?.customMetaData?['mediaBatchId'];
    if (raw is int) {
      return raw;
    }
    if (raw is String) {
      return int.tryParse(raw);
    }
    return null;
  }

  static const _multipleBody = 'AttachmentMessage:Multiple';

  /// `true` when any attachment is past the owner's storage allowance
  /// (`restricted: true`): the server has blanked its media URLs, so the chat
  /// should render a "media unavailable" placeholder instead of a broken image.
  bool get hasRestrictedMedia =>
      attachments?.any((a) => a.restricted == true) ?? false;

  bool get isMultipleAttachmentsMessage =>
      customType == IsmChatCustomMessageType.multipleAttachments ||
      (attachments != null &&
          attachments!.length > 1 &&
          (body == _multipleBody || customType?.value == _multipleBody));

  /// Human-readable caption for media / attachment payloads.
  ///
  /// Prefers [IsmChatMetaData.caption], then non-sentinel [body]. Reused by the
  /// thread panel and [IsmChatRestrictedMediaMessage] so captions stay visible
  /// when metadata is missing or bubble text colors would hide them.
  /// Plain text loaded into the composer for [IsmChatFeature.edit].
  ///
  /// Image / video / file bubbles render [IsmChatMetaData.caption], not [body].
  String get editableComposerText {
    const captionEditableTypes = {
      IsmChatCustomMessageType.image,
      IsmChatCustomMessageType.video,
      IsmChatCustomMessageType.file,
    };
    if (captionEditableTypes.contains(customType)) {
      return attachmentDisplayCaption;
    }
    return body;
  }

  String get attachmentDisplayCaption {
    final fromMeta = metaData?.caption?.trim() ?? '';
    if (fromMeta.isNotEmpty) return fromMeta;
    final trimmedBody = body.trim();
    if (trimmedBody.isEmpty) return '';
    if (IsmChatUtility.isOutboundAttachmentPlaceholderBody(trimmedBody)) {
      return '';
    }
    if (trimmedBody.startsWith('AttachmentMessage:')) return '';
    return trimmedBody;
  }

  /// Caption of a Plain Text (code block) message: `metaData.captionMessage`
  /// only. [body] is the block itself, never a caption.
  String get plainTextCaption => metaData?.caption?.trim() ?? '';

  /// Number of lines in a Plain Text block ([body]); trailing newlines are
  /// not counted.
  int get plainTextLineCount => ismChatPlainTextLineCount(body);

  /// Caption shown under a multi-attachment bubble (metadata, else host [body]).
  String get multipleAttachmentCaption {
    final fromMeta = metaData?.caption?.trim() ?? '';
    if (fromMeta.isNotEmpty) return fromMeta;
    final trimmedBody = body.trim();
    if (trimmedBody.isEmpty || trimmedBody == _multipleBody) return '';
    if (trimmedBody.startsWith('AttachmentMessage:')) return '';
    return trimmedBody;
  }

  /// Caption under [IsmChatMediaGridMessage] — [IsmChatMetaData.caption] only.
  ///
  /// Outbound image/video captions are duplicated in [body] and metadata
  /// (`captionMessage` on the wire). The grid must not fall back to [body] or
  /// batch preview placeholders.
  String get mediaGridCaption => metaData?.caption?.trim() ?? '';

  /// Homogeneous layout for multipleAttachments messages.
  ///
  /// Null when the message mixes grid media with docs or audio. The bubble
  /// partitions those by each attachment's resolved media type instead of
  /// dropping files.
  MultipleAttachmentLayout? get multipleAttachmentLayout {
    final list = attachments;
    if (list == null || list.isEmpty) {
      return null;
    }
    final allDocs = list.every((a) => a.isDocumentAttachment);
    final allGrid = list.every((a) => a.isGridMediaAttachment);
    if (allDocs) {
      return MultipleAttachmentLayout.documentList;
    }
    if (allGrid) {
      return MultipleAttachmentLayout.mediaGrid;
    }
    return null;
  }

  /// One message per document for the conversation docs tab and [IsmDocsView].
  ///
  /// Reuse for multi-attachment document lists the same way as
  /// [syntheticMessagesForGrid] for the media tab.
  List<IsmChatMessageModel> get syntheticMessagesForDocs {
    final list =
        attachments?.where((attachment) => attachment.isDocumentAttachment);
    if (list == null || list.isEmpty) {
      return const [];
    }
    return list.map((attachment) {
      return copyWith(
        customType: IsmChatCustomMessageType.file,
        attachments: [attachment],
      );
    }).toList();
  }

  /// One message per image/video (and gif/sticker) for [IsmChatMediaGridMessage].
  ///
  /// Docs and audio are omitted here so a mixed message does not paint them
  /// as photos. Reuse this for the grid and the conversation media gallery.
  List<IsmChatMessageModel> get syntheticMessagesForGrid {
    final list =
        attachments?.where((attachment) => attachment.isGridMediaAttachment);
    if (list == null || list.isEmpty) {
      return const [];
    }
    return list.map((attachment) {
      final type = attachment.resolvedMediaType;
      final customType = type == IsmChatMediaType.video
          ? IsmChatCustomMessageType.video
          : IsmChatCustomMessageType.image;
      return copyWith(
        customType: customType,
        attachments: [attachment],
      );
    }).toList();
  }

  /// Per-item rows for conversation media tabs and the image/video preview pager.
  ///
  /// Use [includeAudio] for [IsmMediaView] / Group Info media tab; full-screen
  /// swipe preview should pass `includeAudio: false`.
  List<IsmChatMessageModel> toMediaGalleryItems({bool includeAudio = false}) {
    final type = customType;
    if (type == IsmChatCustomMessageType.image ||
        type == IsmChatCustomMessageType.video) {
      return [this];
    }
    if (includeAudio && type == IsmChatCustomMessageType.audio) {
      return [this];
    }
    if (isMultipleAttachmentsMessage ||
        type == IsmChatCustomMessageType.multipleAttachments) {
      final gridItems = syntheticMessagesForGrid;
      if (gridItems.isNotEmpty) {
        return gridItems;
      }
    }
    return const [];
  }

  /// Per-item rows for the conversation docs tab (one row per file).
  List<IsmChatMessageModel> toDocsGalleryItems() {
    if (customType == IsmChatCustomMessageType.file) {
      return [this];
    }
    if (isMultipleAttachmentsMessage ||
        customType == IsmChatCustomMessageType.multipleAttachments) {
      return syntheticMessagesForDocs;
    }
    return const [];
  }

  /// Whether this chat message contributes to the conversation media tab list
  /// before [expandMediaGalleryItems].
  bool get contributesToConversationMediaTab {
    if ([
      IsmChatCustomMessageType.image,
      IsmChatCustomMessageType.video,
      IsmChatCustomMessageType.audio,
    ].contains(customType)) {
      return true;
    }
    if (isMultipleAttachmentsMessage ||
        customType == IsmChatCustomMessageType.multipleAttachments) {
      return syntheticMessagesForGrid.isNotEmpty;
    }
    return false;
  }

  /// Whether this message contributes to the docs tab in conversation media.
  bool get contributesToConversationDocsTab => toDocsGalleryItems().isNotEmpty;

  /// Matches the same gallery tile (parent message + attachment identity).
  bool matchesMediaGalleryIdentity(IsmChatMessageModel other) {
    if (!hasSameMediaGridIdentityAs(other)) {
      return false;
    }
    final attachment = attachments?.firstOrNull;
    final otherAttachment = other.attachments?.firstOrNull;
    if (attachment == null || otherAttachment == null) {
      return attachment == otherAttachment;
    }
    final idA = (attachment.mediaId ?? '').trim();
    final idB = (otherAttachment.mediaId ?? '').trim();
    if (idA.isNotEmpty && idB.isNotEmpty) {
      return idA == idB;
    }
    final urlA = (attachment.mediaUrl ?? '').trim();
    final urlB = (otherAttachment.mediaUrl ?? '').trim();
    if (urlA.isNotEmpty && urlB.isNotEmpty) {
      return urlA == urlB;
    }
    return false;
  }

  /// Conversation preview for multi-attachment messages.
  String get multipleAttachmentsPreviewLabel {
    final list = attachments;
    if (list == null || list.isEmpty) {
      return IsmChatUtility.resolveMultipleAttachmentsPreviewLabel(
        body: body,
        metaData: metaData,
      );
    }
    final layout = multipleAttachmentLayout;
    if (layout == MultipleAttachmentLayout.documentList) {
      final count = list.length;
      return count > 1 ? '$count Documents' : IsmChatStrings.document;
    }
    if (layout == MultipleAttachmentLayout.mediaGrid) {
      return IsmChatUtility.multipleMediaBatchLabelFromAttachments(list);
    }
    final gridMedia =
        list.where((attachment) => attachment.isGridMediaAttachment);
    if (gridMedia.isNotEmpty) {
      return IsmChatUtility.multipleMediaBatchLabelFromAttachments(gridMedia);
    }
    return IsmChatStrings.document;
  }

  bool get isGridDisplayableMedia =>
      customType == IsmChatCustomMessageType.video ||
      (isGridEligibleMedia && customType == IsmChatCustomMessageType.image);

  /// Bubble sized by [IsmChatMediaGridLayout.chatMediaBubbleMaxWidth] on mobile:
  /// still image, GIF, video, document, contact, location, link (incl. text with
  /// a link preview), or media grid (not stickers).
  ///
  /// Keep this list in sync with surfaces that call
  /// [IsmChatMediaGridLayout.chatMediaBubbleMaxWidth] (image, file, contact,
  /// location, link / [LinkPreviewView]).
  bool get isWideMediaBubble =>
      (customType == IsmChatCustomMessageType.image && !isStickerMessage) ||
      // Cards that match single-image width.
      customType == IsmChatCustomMessageType.file ||
      customType == IsmChatCustomMessageType.contact ||
      customType == IsmChatCustomMessageType.plainText ||
      customType == IsmChatCustomMessageType.location ||
      customType == IsmChatCustomMessageType.link ||
      // Text / bulkAction with an embedded URL preview uses [LinkPreviewView].
      hasValidWebLink ||
      isGridDisplayableMedia ||
      (customType == IsmChatCustomMessageType.multipleAttachments &&
          multipleAttachmentLayout == MultipleAttachmentLayout.mediaGrid);

  bool sharesMediaGridWith(IsmChatMessageModel other) {
    if (!isGridDisplayableMedia || !other.isGridDisplayableMedia) {
      return false;
    }
    if (sentByMe != other.sentByMe) {
      return false;
    }
    final batchA = mediaBatchId;
    final batchB = other.mediaBatchId;
    if (batchA != null && batchB != null) {
      return batchA == batchB;
    }
    return (sentAt - other.sentAt).abs() <=
        IsmChatMediaGridGrouping.timeWindowMs;
  }

  bool hasSameMediaGridIdentityAs(IsmChatMessageModel other) {
    final idA = (messageId ?? '').trim();
    final idB = (other.messageId ?? '').trim();
    if (idA.isNotEmpty && idB.isNotEmpty) {
      return idA == idB;
    }
    return sentAt == other.sentAt && sentByMe == other.sentByMe;
  }
}

/// Flattens chat messages into one gallery row per image/video (and audio when requested).
List<IsmChatMessageModel> expandMediaGalleryItems(
  Iterable<IsmChatMessageModel> messages, {
  bool includeAudio = false,
}) {
  final result = <IsmChatMessageModel>[];
  for (final message in messages) {
    result.addAll(message.toMediaGalleryItems(includeAudio: includeAudio));
  }
  return result;
}

/// Flattens chat messages into one docs-tab row per file attachment.
List<IsmChatMessageModel> expandDocsGalleryItems(
  Iterable<IsmChatMessageModel> messages,
) {
  final result = <IsmChatMessageModel>[];
  for (final message in messages) {
    result.addAll(message.toDocsGalleryItems());
  }
  return result;
}

/// Keeps [IsmChatConversationsController] media / links / docs lists in sync
/// with the current message list (Group Info, contact info, media view).
void syncConversationMediaTabLists(
  IsmChatConversationsController conversationController,
  Iterable<IsmChatMessageModel> messages,
) {
  conversationController.mediaList = expandMediaGalleryItems(
    messages.where((e) => e.contributesToConversationMediaTab),
    includeAudio: true,
  );
  conversationController.mediaListLinks = messages
      .where((e) => e.customType == IsmChatCustomMessageType.link)
      .toList();
  conversationController.mediaListDocs = expandDocsGalleryItems(
    messages.where((e) => e.contributesToConversationDocsTab),
  );
}

/// Index of [tapped] in [gallery]; falls back to attachment identity matching.
int indexInMediaGallery(
  List<IsmChatMessageModel> gallery,
  IsmChatMessageModel tapped, {
  int? attachmentIndex,
}) {
  final direct = gallery.indexOf(tapped);
  if (direct >= 0) {
    return direct;
  }

  var target = tapped;
  if (attachmentIndex != null &&
      tapped.customType == IsmChatCustomMessageType.multipleAttachments) {
    final synthetics = tapped.syntheticMessagesForGrid;
    if (attachmentIndex >= 0 && attachmentIndex < synthetics.length) {
      target = synthetics[attachmentIndex];
    }
  }

  for (var i = 0; i < gallery.length; i++) {
    if (gallery[i].matchesMediaGalleryIdentity(target)) {
      return i;
    }
  }
  return -1;
}

/// Groups consecutive image/video messages for the chat grid UI.
class IsmChatMediaGridGrouping {
  IsmChatMediaGridGrouping._();

  static const int timeWindowMs = 10000;

  static List<IsmChatMessageModel> collect(
    List<IsmChatMessageModel> chronologicMessages,
    IsmChatMessageModel anchor,
  ) {
    if (!anchor.isGridDisplayableMedia) {
      return const [];
    }

    final batchId = anchor.mediaBatchId;
    if (batchId != null) {
      final batchGroup = chronologicMessages
          .where(
            (msg) => msg.isGridDisplayableMedia && msg.mediaBatchId == batchId,
          )
          .toList()
        ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
      return batchGroup.length >= 2 ? batchGroup : const [];
    }

    final anchorIndex = chronologicMessages.indexWhere(
      (msg) => msg.hasSameMediaGridIdentityAs(anchor),
    );
    if (anchorIndex == -1) {
      return const [];
    }

    final grouped = <IsmChatMessageModel>[];
    var groupStartIndex = anchorIndex;
    final anchorMessage = chronologicMessages[anchorIndex];

    for (var i = anchorIndex; i >= 0; i--) {
      final msg = chronologicMessages[i];
      if (!msg.isGridDisplayableMedia ||
          msg.sentByMe != anchorMessage.sentByMe) {
        break;
      }
      if (!msg.sharesMediaGridWith(anchorMessage)) {
        break;
      }
      groupStartIndex = i;
    }

    for (var i = groupStartIndex; i < chronologicMessages.length; i++) {
      final msg = chronologicMessages[i];
      if (!msg.isGridDisplayableMedia ||
          msg.sentByMe != anchorMessage.sentByMe) {
        break;
      }
      if (grouped.isNotEmpty &&
          !msg.sharesMediaGridWith(chronologicMessages[groupStartIndex])) {
        break;
      }
      if (grouped.isNotEmpty) {
        final last = grouped.last;
        if ((msg.sentAt - last.sentAt).abs() > timeWindowMs &&
            msg.mediaBatchId == null) {
          break;
        }
      }
      grouped.add(msg);
    }

    return grouped.length >= 2 ? grouped : const [];
  }

  static bool isGridHost(
    List<IsmChatMessageModel> group,
    IsmChatMessageModel current,
  ) =>
      group.length >= 2 && group.first.hasSameMediaGridIdentityAs(current);

  static bool shouldHide(
    List<IsmChatMessageModel> group,
    IsmChatMessageModel current,
  ) =>
      group.length >= 2 && !group.first.hasSameMediaGridIdentityAs(current);

  /// Messages that should be selected, forwarded, or deleted as one unit when
  /// the user acts on [anchor]. Reuses [collect] so batch actions match the
  /// visible media grid; standalone GIF/sticker rows stay single-message.
  static List<IsmChatMessageModel> collectActionableGroup(
    List<IsmChatMessageModel> chronologicMessages,
    IsmChatMessageModel anchor,
  ) {
    final group = collect(chronologicMessages, anchor);
    return group.length >= 2 ? group : [anchor];
  }

  /// Message to show in the long-press focus menu — the visible grid host, not
  /// an individual tile (consecutive images or a multi-attachment grid slice).
  static IsmChatMessageModel focusMenuAnchor(
    List<IsmChatMessageModel> chronologicMessages,
    IsmChatMessageModel message,
  ) {
    final group = collect(chronologicMessages, message);
    if (group.length >= 2) {
      return group.first;
    }

    final messageId = (message.messageId ?? '').trim();
    if (messageId.isNotEmpty && message.isGridDisplayableMedia) {
      for (final candidate in chronologicMessages) {
        if (candidate.customType ==
                IsmChatCustomMessageType.multipleAttachments &&
            candidate.multipleAttachmentLayout ==
                MultipleAttachmentLayout.mediaGrid &&
            (candidate.messageId ?? '').trim() == messageId) {
          return candidate;
        }
      }
    }

    return message;
  }
}

/// flutter_contacts 2.x helpers for a device [Contact].
///
/// 2.x made [Contact.displayName] nullable and moved image bytes onto [Photo]
/// (`thumbnail` / `fullSize`) instead of a raw byte list on `photo`.
/// Reuse these getters anywhere chat UI reads a device contact so the null
/// and photo-shape handling stays in one place.
extension IsmChatDeviceContactExtension on Contact {
  /// Trimmed display name, or empty when the platform did not provide one.
  String get safeDisplayName => (displayName ?? '').trim();

  /// Avatar bytes. Thumbnail first, then full size. Empty photos are ignored.
  Uint8List? get avatarBytes {
    final bytes = photo?.thumbnail ?? photo?.fullSize;
    if (bytes == null || bytes.isEmpty) return null;
    return bytes;
  }

  /// `[1, 2, 3]` form that `strigToUnit8List` and `IsmChatImage` decode.
  ///
  /// `Uint8List.toString()` is what older builds stored. Do not use
  /// [Photo.toString], which is not a byte list.
  String get avatarBytesString => avatarBytes?.toString() ?? '';

  /// Android E.164 number when present, otherwise the typed number.
  ///
  /// [Phone.normalizedNumber] is null on iOS in flutter_contacts 2.x.
  String? get primaryPhoneNumber {
    if (phones.isEmpty) return null;
    final phone = phones.first;
    final normalized = phone.normalizedNumber;
    if (normalized != null && normalized.isNotEmpty) return normalized;
    return phone.number;
  }
}

/// Shared-contact metadata helpers for device contacts integration.
extension IsmChatContactMetaDatExtension on IsmChatContactMetaDatModel {
  /// Safely decodes [contactImageUrl] (JSON byte list from shared contacts).
  Uint8List? get contactPhotoBytes {
    final raw = contactImageUrl ?? '';
    if (raw.isEmpty) return null;
    try {
      final bytes = raw.strigToUnit8List;
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  /// Builds a [Contact] for [IsmChatUtility.openContactSaveScreen].
  ///
  /// `Name` is required on iOS; setting only the display name is not enough for
  /// the native contact editor to pre-fill fields.
  Contact toFlutterContact() {
    final name = (contactName ?? '').trim();
    final identifier = (contactIdentifier ?? '').trim();
    final parts = name.split(RegExp(r'\s+'));
    final first = parts.isNotEmpty ? parts.first : '';
    final last = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    final bytes = contactPhotoBytes;
    return Contact(
      // displayName is read-only in flutter_contacts 2.x; the editor uses [name].
      name: Name(first: first, last: last),
      phones: identifier.isNotEmpty ? [Phone(number: identifier)] : [],
      // 2.x takes a [Photo], not a raw byte list.
      photo: bytes == null ? null : Photo(thumbnail: bytes, fullSize: bytes),
    );
  }

  /// Opens the device contacts app to save this shared contact.
  Future<void> openExternalInsert() =>
      IsmChatUtility.openContactSaveScreen(toFlutterContact());
}

/// Attachment type helpers (API [mediaType] vs [attachmentType]).
extension IsmChatAttachmentModelExtension on AttachmentModel {
  IsmChatMediaType get resolvedMediaType =>
      attachmentType ?? IsmChatMediaType.image;

  bool get isDocumentAttachment => resolvedMediaType == IsmChatMediaType.file;

  bool get isGridMediaAttachment {
    final type = resolvedMediaType;
    // GIF and sticker sit in the photo grid when they arrive inside
    // AttachmentMessage:Multiple. A lone GIF/sticker message is unchanged.
    return type == IsmChatMediaType.image ||
        type == IsmChatMediaType.video ||
        type == IsmChatMediaType.gif ||
        type == IsmChatMediaType.sticker;
  }

  /// Uppercase label for document rows (e.g. PDF, TXT).
  String get displayExtensionLabel {
    final fromName = name?.split('.').last;
    final ext = (extension?.isNotEmpty == true ? extension : fromName) ?? '';
    final normalized = ext.toUpperCase();
    if (normalized.isNotEmpty && normalized.length <= 6) {
      return normalized;
    }
    return 'FILE';
  }
}

/// GIF / sticker helpers based on [AttachmentModel.attachmentType].
extension IsmChatMessageMediaExtension on IsmChatMessageModel {
  IsmChatMediaType? get primaryAttachmentType =>
      attachments?.firstOrNull?.attachmentType;

  bool get isGifMessage =>
      primaryAttachmentType == IsmChatMediaType.gif ||
      body == IsmChatStrings.gif ||
      (attachments?.firstOrNull?.extension?.toLowerCase() == 'gif' &&
          customType == IsmChatCustomMessageType.image);

  bool get isStickerMessage =>
      primaryAttachmentType == IsmChatMediaType.sticker ||
      body == IsmChatStrings.sticker;

  bool get isGifOrStickerMessage => isGifMessage || isStickerMessage;

  /// Regular photos/videos that participate in the multi-media grid.
  bool get isGridEligibleMedia =>
      (customType == IsmChatCustomMessageType.image &&
          !isGifOrStickerMessage) ||
      customType == IsmChatCustomMessageType.video;

  /// Bubble [customType] for [IsmChatThreadMessageTile].
  ///
  /// Thread attachment sends use `messageType: reply` and wire
  /// `AttachmentMessage:Reply`; the panel should still render photos and
  /// videos via [IsmChatMessageWrapper] like the channel timeline does.
  IsmChatCustomMessageType? get threadPanelBubbleType {
    const directBubbleTypes = [
      IsmChatCustomMessageType.image,
      IsmChatCustomMessageType.video,
      IsmChatCustomMessageType.audio,
      IsmChatCustomMessageType.file,
      IsmChatCustomMessageType.multipleAttachments,
      IsmChatCustomMessageType.location,
      IsmChatCustomMessageType.contact,
      IsmChatCustomMessageType.plainText,
      IsmChatCustomMessageType.link,
    ];
    final type = customType;
    if (type != null && directBubbleTypes.contains(type)) return type;
    if (isMultipleAttachmentsMessage) {
      return IsmChatCustomMessageType.multipleAttachments;
    }
    if (type == IsmChatCustomMessageType.reply ||
        type == IsmChatCustomMessageType.forward) {
      final fromMeta = metaData?.replyMessage?.forMessageType;
      if (fromMeta != null &&
          fromMeta != IsmChatCustomMessageType.text &&
          fromMeta != IsmChatCustomMessageType.reply &&
          fromMeta != IsmChatCustomMessageType.forward) {
        return fromMeta;
      }
      final fromAttachment =
          _threadPanelTypeFromAttachment(primaryAttachmentType);
      if (fromAttachment != null) return fromAttachment;
      if (isGifOrStickerMessage && (attachments?.isNotEmpty ?? false)) {
        return IsmChatCustomMessageType.image;
      }
    }
    return null;
  }

  /// Image vs video for full-screen media preview pagers.
  ///
  /// Thread attachment replies keep `messageType: reply` while the payload is
  /// on [customType] or [threadPanelBubbleType]. Preview must not treat
  /// [IsmChatReplyMessageModel.parentMessageMessageType] as the attachment
  /// type for those rows (it describes the quoted parent, often text).
  IsmChatCustomMessageType? get mediaPreviewContentType {
    if (messageType == IsmChatMessageType.forward) {
      return customType;
    }
    final type = customType;
    if (type == IsmChatCustomMessageType.image ||
        type == IsmChatCustomMessageType.video) {
      return type;
    }
    final bubble = threadPanelBubbleType;
    if (bubble == IsmChatCustomMessageType.image ||
        bubble == IsmChatCustomMessageType.video) {
      return bubble;
    }
    if (messageType == IsmChatMessageType.reply ||
        messageType == IsmChatMessageType.threadReply ||
        type == IsmChatCustomMessageType.reply) {
      return metaData?.replyMessage?.parentMessageMessageType;
    }
    return customType;
  }

  /// Maps the first attachment to a channel bubble type for the thread panel.
  IsmChatCustomMessageType? _threadPanelTypeFromAttachment(
    IsmChatMediaType? attachmentType,
  ) {
    if (attachmentType == null) return null;
    switch (attachmentType) {
      case IsmChatMediaType.image:
      case IsmChatMediaType.gif:
      case IsmChatMediaType.sticker:
        return IsmChatCustomMessageType.image;
      case IsmChatMediaType.video:
        return IsmChatCustomMessageType.video;
      case IsmChatMediaType.audio:
        return IsmChatCustomMessageType.audio;
      case IsmChatMediaType.file:
        return IsmChatCustomMessageType.file;
      case IsmChatMediaType.location:
        return IsmChatCustomMessageType.location;
      case IsmChatMediaType.adminMessage:
        return null;
    }
  }
}

/// Lines in a Plain Text block; CRLF is normalized and trailing blank lines
/// are not counted. Shared by the bubble and the conversation list preview.
int ismChatPlainTextLineCount(String body) {
  final text = body.replaceAll('\r\n', '\n').trimRight();
  if (text.isEmpty) return 0;
  return '\n'.allMatches(text).length + 1;
}
