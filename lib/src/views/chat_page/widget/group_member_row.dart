import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Participants shown in group info before "See all".
const int kGroupMembersPreviewLimit = 10;

/// Prefer "First Last" for display name; fallback to username.
String groupMemberDisplayName(UserDetails member) {
  final fullName =
      '${member.metaData?.firstName ?? ''} ${member.metaData?.lastName ?? ''}'
          .trim();
  return fullName.isNotEmpty ? fullName : member.userName;
}

/// Current user first, then admins, then everyone else by name.
/// Returns a new list.
List<UserDetails> orderGroupMembers(List<UserDetails> members) {
  final selfId = IsmChatConfig.communicationConfig.userConfig.userId;
  int rank(UserDetails m) => m.userId == selfId
      ? 0
      : m.isAdmin
          ? 1
          : 2;
  return [...members]..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      return groupMemberDisplayName(a)
          .toLowerCase()
          .compareTo(groupMemberDisplayName(b).toLowerCase());
    });
}

/// Participant row: 40px avatar, name / username, admin pill or menu hint.
class IsmChatGroupMemberRow extends StatelessWidget {
  const IsmChatGroupMemberRow({
    super.key,
    required this.member,
    required this.controller,
    required this.groupTheme,
    this.fromMembersList = false,
  });

  final UserDetails member;
  final IsmChatPageController controller;
  final IsmChatGroupInfoTheme groupTheme;

  /// Shown on [IsmChatGroupMembersView], a screen above group info.
  final bool fromMembersList;

  static const double _avatar = 40;
  static const double dividerIndent = IsmChatDesignTokens.gutter + _avatar + 12;

  @override
  Widget build(BuildContext context) {
    final tokens = IsmChatDesignTokens.of(context);
    final own = controller.conversation?.usersOwnDetails;
    final isMe =
        IsmChatConfig.communicationConfig.userConfig.userId == member.userId;
    final displayName = groupMemberDisplayName(member);
    return InkWell(
      // Others → profile sheet (Message / Info, plus Make / Dismiss admin and
      // Remove from group when you are an admin); self → no tap.
      onTap: isMe || own?.memberId == member.userId
          ? null
          : () => controller.showUserProfileSheet(
                member,
                fromGroupInfo: true,
                fromMembersList: fromMembersList,
              ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: IsmChatDesignTokens.avatarRowHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: IsmChatDesignTokens.gutter,
            vertical: 8,
          ),
          child: Row(
            children: [
              IsmChatProperties
                      .conversationInfoAssets.groupMemberProfileImageBuilder
                      ?.call(context, member) ??
                  IsmChatImage.profile(
                    IsmChatProperties
                            .conversationInfoAssets.groupMemberProfileImageUrl
                            ?.call(context, member) ??
                        member.profileUrl,
                    name: displayName.capitalizeFirst ?? '',
                    dimensions: _avatar,
                  ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isMe ? IsmChatStrings.you : displayName,
                      style: groupTheme.listTileTitleTextStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      member.userName,
                      style: groupTheme.listTileSubtitleTextStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (member.isAdmin)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: tokens.accentSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    IsmChatStrings.admin,
                    style: groupTheme.adminBadgeTextStyle
                        .copyWith(color: tokens.accent),
                  ),
                )
              else if (own?.isAdmin ?? false)
                Icon(
                  Icons.more_horiz_rounded,
                  color: groupTheme.actionIconColor,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
