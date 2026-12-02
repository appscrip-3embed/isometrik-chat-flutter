import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Bottom sheet with a user's avatar, name, quick actions and an Info row.
///
/// Opened from a group chat by tapping an @mention, or a sender's avatar or
/// name next to a message ([IsmChatPageController.showUserProfileSheet]).
///
/// Actions: **Message** (opens the 1:1 chat), then host actions from
/// [IsmChatPageProperties.userProfileActionsBuilder] (e.g. Voice / Video).
/// **Info** opens Contact Info ([IsmChatUserInfo]).
///
/// Styled from [IsmChatThemeResolver.inChatProfileFromConfig], like Contact
/// Info.
class IsmChatUserProfileSheet extends StatelessWidget {
  const IsmChatUserProfileSheet({
    super.key,
    required this.user,
    this.conversationId = '',
    this.sourceMessage,
  });

  final UserDetails user;

  /// 1:1 conversation id with [user], when one exists (for the avatar).
  final String conversationId;

  /// Message whose mention / sender was tapped. Used to close the thread
  /// panel before switching to the 1:1 chat.
  final IsmChatMessageModel? sourceMessage;

  static const double _avatarSize = 112;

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
    }
    await IsmChatUtility.chatPageController.openDirectChatWithUser(user);
  }

  Future<void> _openInfo() async {
    if (!IsmChatUtility.chatPageControllerRegistered) return;
    await IsmChatUtility.chatPageController.showUserDetails(user);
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
                  onTap: () => _closeThen(context, _openChat),
                ),
                for (final action in hostActions)
                  IsmChatInfoAction(
                    iconWidget: action.icon,
                    label: action.label,
                    backgroundColor: profileTheme.cardBackgroundColor,
                    onTap: () => _closeThen(context, action.onTap),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            IsmChatSectionCard(
              color: profileTheme.cardBackgroundColor,
              children: [
                IsmChatSettingsTile(
                  icon: Icons.info_outline_rounded,
                  title: IsmChatStrings.info,
                  titleStyle: profileTheme.listTileTitleStyle,
                  onTap: () => _closeThen(context, _openInfo),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
