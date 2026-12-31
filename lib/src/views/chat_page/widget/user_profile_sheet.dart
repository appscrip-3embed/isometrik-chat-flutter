import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Bottom sheet with a user's avatar, name, quick actions and an Info row.
///
/// Opened from a group chat by tapping an @mention, or a sender's avatar or
/// name next to a message, and from a group-info participant row
/// ([IsmChatPageController.showUserProfileSheet]).
///
/// Actions: **Message** (opens the 1:1 chat), then host actions from
/// [IsmChatPageProperties.userProfileActionsBuilder] (e.g. Voice / Video).
/// **Info** opens Contact Info ([IsmChatUserInfo]). From group info
/// ([groupMember] set), group admins also get **Make group admin** /
/// **Dismiss as admin** and **Remove from group**.
///
/// Styled from [IsmChatThemeResolver.inChatProfileFromConfig], like Contact
/// Info.
class IsmChatUserProfileSheet extends StatelessWidget {
  const IsmChatUserProfileSheet({
    super.key,
    required this.user,
    this.conversationId = '',
    this.sourceMessage,
    this.groupMember,
    this.fromMembersList = false,
  });

  final UserDetails user;

  /// 1:1 conversation id with [user], when one exists (for the avatar).
  final String conversationId;

  /// Message whose mention / sender was tapped. Used to close the thread
  /// panel before switching to the 1:1 chat.
  final IsmChatMessageModel? sourceMessage;

  /// Group participant row this sheet was opened from (group info), with its
  /// group role and member id. Null when opened from the chat.
  final UserDetails? groupMember;

  /// Opened from [IsmChatGroupMembersView], a route above group info.
  final bool fromMembersList;

  bool get _fromGroupInfo => groupMember != null;

  static const double _avatarSize = 112;

  /// Top corners of the sheet ([IsmChatPageController.showUserProfileSheet]).
  static const double sheetRadius = 40;

  /// Quick-action buttons and the options card.
  static const double _cardRadius = 24;

  void _closeThen(BuildContext context, FutureOr<void> Function() action) {
    Navigator.of(context).pop();
    unawaited(Future<void>.sync(action));
  }

  Future<void> _openChat() async {
    if (!IsmChatUtility.chatPageControllerRegistered) return;
    final message = sourceMessage;
    if (message != null &&
        IsmChatThreadCoordinator.isMessageInOpenThreadPanel(message)) {
      // The thread panel is a route above the chat page, which the 1:1 chat
      // is rebound into.
      IsmChatUtility.hideKeyboard();
      IsmChatRoute.goBack<void>();
    } else if (_fromGroupInfo &&
        !IsmChatResponsive.isWeb(
          IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
        )) {
      // Group info is a route above the chat page on mobile (on web it is a
      // side panel that [openDirectChatWithUser] closes).
      IsmChatRoute.goBack<void>();
      if (fromMembersList) IsmChatRoute.goBack<void>();
    }
    await IsmChatUtility.chatPageController.openDirectChatWithUser(user);
  }

  Future<void> _openInfo() async {
    if (!IsmChatUtility.chatPageControllerRegistered) return;
    await IsmChatUtility.chatPageController.showUserDetails(
      user,
      fromMessagePage: !_fromGroupInfo,
    );
  }

  /// Make / dismiss admin and remove: only from group info, only for admins.
  bool _showAdminActions(IsmChatConversationModel? conversation) {
    final member = groupMember;
    if (member == null || conversation == null) return false;
    if (conversation.isGroup != true) return false;
    final own = conversation.usersOwnDetails;
    if (!(own?.isAdmin ?? false)) return false;
    return own?.memberId != member.userId &&
        IsmChatConfig.communicationConfig.userConfig.userId != member.userId;
  }

  @override
  Widget build(BuildContext context) {
    final profileTheme = IsmChatThemeResolver.inChatProfileFromConfig(context);
    final tokens = IsmChatDesignTokens.of(context);
    final displayName =
        IsmChatUserProfileDisplay.title(user).capitalizeFirst ?? '';
    final conversation = IsmChatUtility.chatPageControllerRegistered
        ? IsmChatUtility.chatPageController.conversation
        : null;
    final hostActions = IsmChatProperties
            .chatPageProperties.userProfileActionsBuilder
            ?.call(context, user, conversation) ??
        const <IsmChatProfileAction>[];

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          IsmChatDesignTokens.gutter,
          12,
          IsmChatDesignTokens.gutter,
          24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                style: IconButton.styleFrom(
                  backgroundColor: profileTheme.cardBackgroundColor,
                ),
                icon: Icon(Icons.close_rounded, color: profileTheme.iconColor),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            IsmChatInfoHeader(
              avatar: IsmChatConversationCardProfileImage(
                conversation: IsmChatUserProfileDisplay.conversationForAvatar(
                  user: user,
                  conversationId: conversationId,
                ),
                dimensions: _avatarSize,
                fallbackUrl: user.profileUrl,
                displayName: displayName,
              ),
              title: displayName,
              titleStyle: profileTheme.primaryTextStyle.copyWith(
                fontSize: tokens.headline.fontSize,
                fontWeight: FontWeight.w700,
              ),
              subtitle: IsmChatUserProfileDisplay.subtitle(user),
              subtitleStyle: profileTheme.listTileSubtitleStyle.copyWith(
                fontSize: tokens.subhead.fontSize,
              ),
              actions: [
                IsmChatInfoAction(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: IsmChatStrings.message,
                  backgroundColor: profileTheme.cardBackgroundColor,
                  borderRadius: _cardRadius,
                  onTap: () => _closeThen(context, _openChat),
                ),
                for (final action in hostActions)
                  IsmChatInfoAction(
                    iconWidget: action.icon,
                    label: action.label,
                    backgroundColor: profileTheme.cardBackgroundColor,
                    borderRadius: _cardRadius,
                    onTap: () => _closeThen(context, action.onTap),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            IsmChatSectionCard(
              color: profileTheme.cardBackgroundColor,
              borderRadius: _cardRadius,
              dividerIndent: IsmChatSettingsTile.iconDividerIndent,
              children: [
                IsmChatSettingsTile(
                  icon: Icons.info_outline_rounded,
                  title: IsmChatStrings.info,
                  titleStyle: profileTheme.listTileTitleStyle,
                  onTap: () => _closeThen(context, _openInfo),
                ),
                if (_showAdminActions(conversation)) ...[
                  IsmChatSettingsTile(
                    icon: groupMember!.isAdmin
                        ? Icons.remove_moderator_outlined
                        : Icons.admin_panel_settings_outlined,
                    title: groupMember!.isAdmin
                        ? IsmChatStrings.revokeAdmin
                        : IsmChatStrings.makeAdmin,
                    titleStyle: profileTheme.listTileTitleStyle,
                    destructive: groupMember!.isAdmin,
                    onTap: () => _closeThen(
                      context,
                      () => IsmChatUtility.chatPageController
                          .confirmToggleGroupAdmin(groupMember!),
                    ),
                  ),
                  IsmChatSettingsTile(
                    icon: Icons.person_remove_outlined,
                    title: IsmChatStrings.removeFromGroup,
                    titleStyle: profileTheme.listTileTitleStyle,
                    destructive: true,
                    onTap: () => _closeThen(
                      context,
                      () => IsmChatUtility.chatPageController
                          .confirmRemoveGroupMember(groupMember!),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
