import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatPageHeader extends StatelessWidget implements PreferredSizeWidget {
  IsmChatPageHeader({
    this.onTap,
    super.key,
  });

  final VoidCallback? onTap;

  @override
  Size get preferredSize => Size.fromHeight(barHeight());

  /// Header height: the host `header.height` when set, else
  /// [IsmChatDimens.appBarHeight]. Shared with [IsmChatMessageSearchHeader].
  static double barHeight() {
    if (IsmChatUtility.chatPageControllerRegistered) {
      return IsmChatProperties.chatPageProperties.header?.height?.call(
              IsmChatConfig.kNavigatorKey.currentContext ??
                  IsmChatConfig.context,
              IsmChatUtility.chatPageController.conversation) ??
          IsmChatDimens.appBarHeight;
    }
    return IsmChatDimens.appBarHeight;
  }

  /// Most names the group subtitle lists before "and others".
  static const int maxGroupSubtitleNames = 3;

  /// Group subtitle: "You" first, then members' full names A–Z; past
  /// [maxGroupSubtitleNames] it ends with "and others"
  /// (e.g. "You, Rasika, Mahi and others").
  ///
  /// The chat opens with the member preview from the chat list and swaps in
  /// the full list from conversation details a moment later. Sorting by name
  /// (not server order) and counting from [membersCount] (the group size,
  /// known from the start) keep the line from changing when that happens.
  static String groupMembersSubtitle(
    List<UserDetails> members, {
    required String myUserId,
    int? membersCount,
  }) {
    final others = [
      for (final member in members)
        if (member.userId != myUserId) member.displayName,
    ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final names = [
      if (members.any((m) => m.userId == myUserId)) IsmChatStrings.you,
      ...others,
    ];
    final total = math.max(names.length, membersCount ?? 0);
    if (total <= maxGroupSubtitleNames) return names.join(', ');
    return IsmChatStrings.groupMembersAndOthers(
      names.take(maxGroupSubtitleNames).join(', '),
    );
  }

  final issmChatConversationsController = IsmChatUtility.conversationController;

  /// Fallback-avatar colors that stay legible on [headerColor].
  ///
  /// The default avatar paints [IsmChatThemeData.primaryColor] initials on a
  /// 20% primary fill. On the default header (also primary) both blend into
  /// the header and the initials disappear. Keep the default look when it is
  /// readable; otherwise switch to a black/white foreground for [headerColor].
  static ({Color? fill, Color? initials}) _avatarColors(Color headerColor) {
    final primary =
        IsmChatConfig.chatTheme.primaryColor ?? IsmChatColors.primaryColorLight;
    final defaultFill =
        Color.alphaBlend(primary.applyIsmOpacity(0.2), headerColor);
    if (IsmChatDesignTokens.contrastRatio(primary, defaultFill) >= 3) {
      return (fill: null, initials: null);
    }
    final foreground = IsmChatDesignTokens.foregroundFor(headerColor);
    return (
      fill: Color.alphaBlend(foreground.applyIsmOpacity(0.2), headerColor),
      initials: foreground,
    );
  }

  @override
  Widget build(BuildContext context) => GetBuilder<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) {
          // Get the background color to determine icon brightness
          final backgroundColor =
              IsmChatConfig.chatTheme.chatPageHeaderTheme?.backgroundColor ??
                  IsmChatConfig.chatTheme.primaryColor ??
                  IsmChatColors.primaryColorLight;

          // Determine if background is light or dark
          // computeLuminance() returns a value between 0.0 (dark) and 1.0 (light)
          // If luminance > 0.5, it's a light color, use dark icons
          // If luminance <= 0.5, it's a dark color, use light icons
          final isLightBackground = backgroundColor.computeLuminance() > 0.5;
          final avatarColors = _avatarColors(backgroundColor);
          // Multi-select (WhatsApp): same header, no back / profile tap /
          // actions; a close button on the right ends selection.
          final isSelecting = controller.isMessageSeleted;
          final headerTap = isSelecting ? null : onTap;
          final iconColor =
              IsmChatConfig.chatTheme.chatPageHeaderTheme?.iconColor ??
                  IsmChatColors.whiteColor;
          final iconBrightness = isLightBackground
              ? Brightness.dark // Dark icons for light backgrounds
              : Brightness.light; // Light icons for dark backgrounds

          // Determine status bar brightness (opposite of icon brightness for iOS)
          final statusBarBrightness = isLightBackground
              ? Brightness.light // Light status bar for light backgrounds
              : Brightness.dark; // Dark status bar for dark backgrounds

          // Get custom system UI overlay style if provided
          final customStyle =
              IsmChatConfig.chatTheme.chatPageHeaderTheme?.systemUiOverlayStyle;

          // Always use calculated icon brightness and status bar brightness
          // Make status bar transparent so it shows the header background color
          // Merge with custom style if provided, but override icon/brightness settings
          final systemUiOverlayStyle = customStyle != null
              ? customStyle.copyWith(
                  statusBarBrightness: statusBarBrightness,
                  statusBarIconBrightness: iconBrightness,
                  statusBarColor: Colors
                      .transparent, // Transparent to show header background
                )
              : SystemUiOverlayStyle(
                  statusBarBrightness: statusBarBrightness,
                  statusBarIconBrightness: iconBrightness,
                  statusBarColor: Colors
                      .transparent, // Transparent to show header background
                );

          return PreferredSize(
            preferredSize: preferredSize,
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              sized: false,
              value: systemUiOverlayStyle,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: IsmChatConfig
                          .chatTheme.chatPageHeaderTheme?.backgroundColor ??
                      IsmChatConfig.chatTheme.primaryColor ??
                      IsmChatColors.primaryColorLight,
                ),
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.max,
                    children: [
                      // Flexible toolbar so [header.bottom] does not overflow
                      // when preferred height is slightly tight.
                      Expanded(
                        child: Container(
                          color: IsmChatConfig.chatTheme.chatPageHeaderTheme
                                  ?.backgroundColor ??
                              IsmChatConfig.chatTheme.primaryColor,
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisSize: MainAxisSize.max,
                            children: [
                              if (!IsmChatResponsive.isWeb(context) &&
                                  !isSelecting) ...[
                                IconButton(
                                  onPressed: () async {
                                    var updateLastMessage = false;
                                    controller.closeOverlay();
                                    if (IsmChat.i.chatPageTag == null) {
                                      IsmChatRoute.goBack<void>();
                                      updateLastMessage =
                                          await controller.updateLastMessage();
                                    }
                                    IsmChatProperties
                                        .chatPageProperties.header?.onBackTap
                                        ?.call(updateLastMessage);
                                  },
                                  icon: Icon(
                                    Icons.arrow_back_rounded,
                                    // IsmChat.i.chatPageTag == null
                                    //     ? Icons.arrow_back_rounded
                                    //     : Icons.close_rounded,
                                    color: IsmChatConfig.chatTheme
                                            .chatPageHeaderTheme?.iconColor ??
                                        IsmChatColors.whiteColor,
                                  ),
                                )
                              ] else ...[
                                IsmChatDimens.boxWidth16,
                              ],
                              IsmChatTapHandler(
                                onTap: headerTap,
                                child: IsmChatProperties
                                        .chatPageProperties.header
                                        ?.profileImageBuilder
                                        ?.call(
                                            context,
                                            controller.conversation,
                                            controller.conversation
                                                    ?.profileUrl ??
                                                '') ??
                                    IsmChatImage.profile(
                                      IsmChatProperties
                                              .chatPageProperties
                                              .header
                                              ?.profileImageUrl
                                              ?.call(
                                                  context,
                                                  controller.conversation,
                                                  controller.conversation
                                                          ?.profileUrl ??
                                                      '') ??
                                          controller
                                              .conversation?.profileUrl ??
                                          '',
                                      name: IsmChatProperties
                                              .chatPageProperties
                                              .header
                                              ?.title
                                              ?.call(
                                                  context,
                                                  controller.conversation,
                                                  controller.conversation
                                                          ?.chatName ??
                                                      '') ??
                                          controller.conversation?.chatName,
                                      dimensions: IsmChatDimens.fifty,
                                      backgroundColor: avatarColors.fill,
                                      initialsColor: avatarColors.initials,
                                      isNetworkImage: (IsmChatProperties
                                                  .chatPageProperties
                                                  .header
                                                  ?.profileImageUrl
                                                  ?.call(
                                                      context,
                                                      controller.conversation,
                                                      controller.conversation
                                                              ?.profileUrl ??
                                                          '') ??
                                              controller.conversation
                                                  ?.profileUrl ??
                                              '')
                                          .isValidUrl,
                                    ),
                              ),
                              IsmChatDimens.boxWidth8,
                              Expanded(
                                child: _TitleSubTitleWidget(
                                  onTap: headerTap,
                                  controller: controller,
                                ),
                              ),
                              if (isSelecting) ...[
                                IsmChatHeaderCloseButton(
                                  color: iconColor,
                                  background: backgroundColor,
                                  onTap: controller.exitMessageSelection,
                                ),
                                IsmChatDimens.boxWidth12,
                              ] else if (IsmChatProperties
                                      .chatPageProperties.header
                                      ?.actionBuilder !=
                                  null) ...[
                                IsmChatProperties.chatPageProperties.header
                                        ?.actionBuilder
                                        ?.call(
                                      context,
                                      controller.conversation,
                                    ) ??
                                    const SizedBox.square()
                              ],
                              // Host can hide it via
                              // IsmChatPageHeaderProperties.showMoreMenu.
                              if (isSelecting)
                                const SizedBox.shrink()
                              else if (IsmChatProperties
                                      .chatPageProperties.header
                                      ?.showMoreMenu !=
                                  false)
                                _PopupMenuWidget(
                                  controller: controller,
                                )
                              else
                                // Keeps the title / member list off the
                                // screen edge when the menu is hidden.
                                IsmChatDimens.boxWidth16,
                            ],
                          ),
                        ),
                      ),
                      IsmChatProperties.chatPageProperties.header?.bottom?.call(
                            context,
                            controller.conversation,
                          ) ??
                          const SizedBox.shrink(),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
}

/// Round "X" on the chat header (WhatsApp's close button): ends
/// multi-select and in-chat search, so both look the same.
///
/// [color] is the header icon color; the circle is a light veil of it over
/// [background] (the header color), visible on any header color.
class IsmChatHeaderCloseButton extends StatelessWidget {
  const IsmChatHeaderCloseButton({
    super.key,
    required this.color,
    required this.background,
    required this.onTap,
    this.tooltip,
  });

  final Color color;
  final Color background;
  final VoidCallback onTap;

  /// Semantics label. Null uses the platform "Close" label.
  final String? tooltip;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tooltip ?? MaterialLocalizations.of(context).closeButtonTooltip,
        child: IsmChatTapHandler(
          onTap: onTap,
          child: Container(
            width: IsmChatDimens.forty,
            height: IsmChatDimens.forty,
            decoration: BoxDecoration(
              color: Color.alphaBlend(color.applyIsmOpacity(0.12), background),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(Icons.close_rounded, color: color, size: 24),
          ),
        ),
      );
}

class _TitleSubTitleWidget extends StatelessWidget {
  const _TitleSubTitleWidget({this.onTap, required this.controller});

  final IsmChatPageController controller;
  final VoidCallback? onTap;

  String _resolvedHeaderTitle() {
    final conversation = controller.conversation;
    if (conversation == null) return '';

    // Keep group title as-is.
    if (conversation.isGroup == true) {
      return conversation.chatName;
    }

    if (conversation.isSelfChat) {
      return conversation.chatName;
    }

    final firstName = conversation.opponentDetails?.metaData?.firstName ?? '';
    final lastName = conversation.opponentDetails?.metaData?.lastName ?? '';
    final fullName = '$firstName $lastName'.trim();
    if (fullName.isNotEmpty) {
      return fullName;
    }

    return conversation.opponentDetails?.userName ?? conversation.chatName;
  }

  /// Single-line title within the [Expanded] header column; [crossAxisAlignment]
  /// on the parent must be [CrossAxisAlignment.stretch] so width is bounded.
  Widget _buildHeaderTitle(BuildContext context, String title) {
    final resolvedTitle =
        IsmChatProperties.chatPageProperties.header?.title?.call(
              context,
              controller.conversation,
              title,
            ) ??
            title;

    final titleStyle =
        IsmChatConfig.chatTheme.chatPageHeaderTheme?.titleStyle ??
            IsmChatStyles.w600White16;

    return IsmChatProperties.chatPageProperties.header?.titleBuilder?.call(
          context,
          controller.conversation,
          title,
        ) ??
        Text(
          resolvedTitle,
          style: titleStyle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
        );
  }

  @override
  Widget build(BuildContext context) {
    final headerTitle = _resolvedHeaderTitle();

    return IsmChatTapHandler(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: _buildHeaderTitle(context, headerTitle),
          ),
          if (IsmChatProperties.chatPageProperties.header?.subtitleBuilder !=
              null) ...[
            Obx(
              () =>
                  IsmChatProperties.chatPageProperties.header?.subtitleBuilder
                      ?.call(
                    context,
                    controller.conversation,
                  ) ??
                  IsmChatDimens.box0,
            )
          ] else ...[
            (!(controller.conversation?.isChattingAllowed == true))
                ? IsmChatDimens.box0
                : IsmChatProperties.chatPageProperties.header?.subtitle != null
                    ? Text(
                        IsmChatProperties.chatPageProperties.header?.subtitle
                                ?.call(
                              context,
                              controller.conversation,
                            ) ??
                            IsmChatStrings.tapInfo,
                        style: IsmChatConfig
                                .chatTheme.chatPageHeaderTheme?.subtileStyle ??
                            IsmChatStyles.w400White12,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                      )
                    : Obx(
                        () {
                          if (controller.conversation?.isSelfChat == true) {
                            return Text(
                              IsmChatProperties.chatPageProperties.header
                                      ?.subtitle
                                      ?.call(
                                    context,
                                    controller.conversation,
                                  ) ??
                                  IsmChatStrings.messageYourself,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: IsmChatConfig.chatTheme.chatPageHeaderTheme
                                      ?.subtileStyle ??
                                  IsmChatStyles.w400White12,
                            );
                          }
                          // Priority order: Typing > Online > Last Seen
                          // Check if someone is typing first (highest priority)
                          if (controller.conversation?.isSomeoneTyping ==
                              true) {
                            return Text(
                              controller.conversation?.typingUsers ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: IsmChatConfig.chatTheme.chatPageHeaderTheme
                                      ?.subtileStyle ??
                                  IsmChatStyles.w400White12,
                            );
                          }

                          // For groups, the member list must stay within the [Expanded]
                          // title column — a fixed % of *screen* width was wider than
                          // that column and caused [Row] overflow, clipping
                          // [actionBuilder] and the overflow menu on mobile.
                          if (controller.conversation?.isGroup == true) {
                            return Text(
                              controller.conversation?.members?.isNullOrEmpty ==
                                      true
                                  ? controller.isBroadcast
                                      ? '${controller.conversation?.membersCount} ${IsmChatStrings.participants.toUpperCase()}'
                                      : IsmChatStrings.tapInfo
                                  : IsmChatPageHeader.groupMembersSubtitle(
                                      controller.conversation?.members ?? [],
                                      myUserId: IsmChatConfig
                                          .communicationConfig
                                          .userConfig
                                          .userId,
                                      membersCount:
                                          controller.conversation?.membersCount,
                                    ),
                              style: IsmChatConfig.chatTheme.chatPageHeaderTheme
                                      ?.subtileStyle ??
                                  IsmChatStyles.w400White12,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            );
                          }

                          // For one-on-one chats, check online status before last seen
                          // This ensures that when typing stops, if user is online, it shows "Online" not "Last seen"
                          final opponentDetails =
                              controller.conversation?.resolvedOpponentDetails;
                          final isOnline = opponentDetails?.online ?? false;

                          if (isOnline) {
                            return Text(
                              IsmChatStrings.online,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: IsmChatConfig.chatTheme.chatPageHeaderTheme
                                      ?.subtileStyle ??
                                  IsmChatStyles.w400White12,
                            );
                          }

                          // If not online, show last seen timestamp
                          final lastActive = opponentDetails?.lastSeen;

                          return Text(
                            (lastActive != null && lastActive > 0)
                                ? lastActive.toCurrentTimeStirng()
                                : IsmChatStrings.tapInfo,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: IsmChatConfig.chatTheme.chatPageHeaderTheme
                                    ?.subtileStyle ??
                                IsmChatStyles.w400White12,
                          );
                        },
                      ),
          ]
        ],
      ),
    );
  }
}

class _PopupMenuWidget extends StatelessWidget {
  const _PopupMenuWidget({required this.controller});

  final IsmChatPageController controller;

  /// Host-app header overrides (`IsmChatPageProperties.header`).
  IsmChatPageHeaderProperties? get _header =>
      IsmChatProperties.chatPageProperties.header;

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
        color:
            IsmChatConfig.chatTheme.chatPageHeaderTheme?.popupBackgroundColor,
        // App override: IsmChatPageHeaderProperties.moreMenuIcon
        icon: _header?.moreMenuIcon ??
            Icon(
              Icons.more_vert,
              color: IsmChatConfig.chatTheme.chatPageHeaderTheme?.iconColor ??
                  IsmChatColors.whiteColor,
            ),
        shape: IsmChatConfig.chatTheme.chatPageHeaderTheme?.popupShape,
        shadowColor:
            IsmChatConfig.chatTheme.chatPageHeaderTheme?.popupshadowColor,
        itemBuilder: (context) => [
          if (IsmChatProperties.chatPageProperties.features
              .contains(IsmChatFeature.searchMessage)) ...[
            PopupMenuItem(
              value: 1,
              child: Row(
                children: [
                  // App override: IsmChatPageHeaderProperties.searchMessageIcon
                  _header?.searchMessageIcon ??
                      Icon(
                        Icons.search_rounded,
                        color: IsmChatConfig
                                .chatTheme.chatPageHeaderTheme?.iconColor ??
                            IsmChatConfig.chatTheme.primaryColor,
                      ),
                  IsmChatDimens.boxWidth8,
                  Text(
                    IsmChatStrings.search,
                    style: IsmChatConfig
                        .chatTheme.chatPageHeaderTheme?.popupLableStyle,
                  )
                ],
              ),
            )
          ],
          if (IsmChatProperties.chatPageProperties.features
              .contains(IsmChatFeature.chageWallpaper)) ...[
            PopupMenuItem(
              value: 2,
              child: Row(
                children: [
                  // App override: IsmChatPageHeaderProperties.changeWallpaperIcon
                  _header?.changeWallpaperIcon ??
                      Icon(
                        Icons.wallpaper_rounded,
                        color: IsmChatConfig
                                .chatTheme.chatPageHeaderTheme?.iconColor ??
                            IsmChatConfig.chatTheme.primaryColor,
                      ),
                  IsmChatDimens.boxWidth8,
                  Text(
                    IsmChatStrings.wallpaper,
                    style: IsmChatConfig
                        .chatTheme.chatPageHeaderTheme?.popupLableStyle,
                  )
                ],
              ),
            )
          ],
          if ((!(controller.conversation?.isGroup ?? false)) &&
              controller.conversation?.isSelfChat != true &&
              controller.conversation?.isOpponentDetailsEmpty == false &&
              (controller.conversation?.conversationId?.isNotEmpty ?? false))
            PopupMenuItem(
              value: 3,
              child: Row(
                children: [
                  // App override: blockUserIcon / unblockUserIcon
                  _header?.blockUserIcon ??
                      Icon(
                        Icons.block,
                        color: IsmChatConfig
                                .chatTheme.chatPageHeaderTheme?.iconColor ??
                            IsmChatColors.redColor,
                      ),
                  IsmChatDimens.boxWidth8,
                  Text(
                    controller.conversation?.isBlockedByMe == true
                        ? IsmChatStrings.unBlockUser
                        : IsmChatStrings.blockUser,
                    style: IsmChatConfig
                        .chatTheme.chatPageHeaderTheme?.popupLableStyle,
                  )
                ],
              ),
            ),
          if (IsmChatProperties.chatPageProperties.features
              .contains(IsmChatFeature.markConversationUnread)) ...[
            PopupMenuItem(
              value: 7,
              child: Row(
                children: [
                  Icon(
                    Icons.mark_chat_unread_outlined,
                    color: IsmChatConfig
                            .chatTheme.chatPageHeaderTheme?.iconColor ??
                        IsmChatConfig.chatTheme.primaryColor,
                  ),
                  IsmChatDimens.boxWidth8,
                  Text(
                    IsmChatStrings.markAsUnread,
                    style: IsmChatConfig
                        .chatTheme.chatPageHeaderTheme?.popupLableStyle,
                  ),
                ],
              ),
            ),
          ],
          if (IsmChatProperties.chatPageProperties.features
              .contains(IsmChatFeature.clearChat)) ...[
            PopupMenuItem(
              value: 4,
              child: Row(
                children: [
                  // App override: IsmChatPageHeaderProperties.clearChatIcon
                  _header?.clearChatIcon ??
                      Icon(
                        Icons.delete,
                        color: IsmChatConfig
                                .chatTheme.chatPageHeaderTheme?.iconColor ??
                            IsmChatColors.blackColor,
                      ),
                  IsmChatDimens.boxWidth8,
                  Text(
                    IsmChatStrings.clearChat,
                    style: IsmChatConfig
                        .chatTheme.chatPageHeaderTheme?.popupLableStyle,
                  )
                ],
              ),
            ),
          ],
          if ((controller.conversation?.lastMessageDetails?.customType ==
                      IsmChatCustomMessageType.removeMember &&
                  controller.conversation?.lastMessageDetails?.userId ==
                      IsmChatConfig.communicationConfig.userConfig.userId) ||
              controller.isActionAllowed == true) ...[
            PopupMenuItem(
              value: 5,
              child: Row(
                children: [
                  // App override: IsmChatPageHeaderProperties.deleteGroupIcon
                  _header?.deleteGroupIcon ??
                      Icon(
                        Icons.group_off_rounded,
                        color: IsmChatConfig
                                .chatTheme.chatPageHeaderTheme?.iconColor ??
                            IsmChatColors.redColor,
                      ),
                  IsmChatDimens.boxWidth8,
                  Text(
                    IsmChatStrings.deleteGroup,
                    style: IsmChatConfig
                            .chatTheme.chatPageHeaderTheme?.popupLableStyle ??
                        IsmChatStyles.w500Black12
                            .copyWith(color: IsmChatColors.redColor),
                  )
                ],
              ),
            ),
          ],
          if (IsmChatProperties.chatPageProperties.header != null &&
              IsmChatProperties.chatPageProperties.header?.popupItems !=
                  null) ...[
            ...IsmChatProperties.chatPageProperties.header!
                .popupItems!(context, controller.conversation)
                .map(
              (e) => PopupMenuItem(
                value:
                    (IsmChatProperties.chatPageProperties.header?.popupItems!(
                                    context, controller.conversation) ??
                                [])
                            .indexOf(e) +
                        6,
                child: Row(
                  children: [
                    Icon(
                      e.icon,
                      color: e.color,
                    ),
                    IsmChatDimens.boxWidth8,
                    Text(
                      e.label,
                      style: IsmChatConfig
                          .chatTheme.chatPageHeaderTheme?.popupLableStyle,
                    )
                  ],
                ),
              ),
            )
          ]
        ],
        elevation: 2,
        onSelected: (value) {
          if (value == 4 || value == 5) {
            controller.showDialogForClearChatAndDeleteGroup(
                isGroupDelete: value == 5);
          } else if (value == 3) {
            controller.handleBlockUnblock();
          } else if (value == 2) {
            controller.addWallpaper();
          } else if (value == 1) {
            // Search inside the chat itself (header field + match bar).
            if (IsmChatResponsive.isWeb(context) &&
                IsmChatUtility.conversationController.isRenderChatPageaScreen ==
                    IsRenderChatPageScreen.messageSearchView) {
              IsmChatUtility.conversationController.isRenderChatPageaScreen =
                  IsRenderChatPageScreen.none;
            }
            controller.startMessageSearch();
          } else if (value == 7) {
            unawaited(controller.markConversationUnread());
          } else {
            IsmChatProperties.chatPageProperties.header?.popupItems
                ?.call(context, controller.conversation)[value - 6]
                .onTap(controller.conversation);
          }
        },
      );
}
