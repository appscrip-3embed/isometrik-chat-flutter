import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Group / 1:1 conversation info. Colors from [IsmChatThemeResolver.groupInfoFromConfig].
class IsmChatConverstaionInfoView extends StatefulWidget {
  /// Creates a conversation info view widget.
  ///
  /// **Parameters:**
  /// - `conversationId`: Optional conversation ID. If provided, will fetch details for this conversation.
  /// - `conversation`: Optional conversation model. If provided, will use this directly.
  ///                   If both are null, will use the current conversation from chat page controller.
  ///
  /// **Usage:**
  /// - When called from within chat context: `IsmChatConverstaionInfoView()`
  /// - When called from outside: `IsmChatConverstaionInfoView(conversationId: '...', conversation: ...)`
  const IsmChatConverstaionInfoView({
    super.key,
    this.conversationId,
    this.conversation,
  });

  /// Optional conversation ID to fetch details for
  final String? conversationId;

  /// Optional conversation model to display
  final IsmChatConversationModel? conversation;

  @override
  State<IsmChatConverstaionInfoView> createState() =>
      _IsmChatConverstaionInfoViewState();
}

class _IsmChatConverstaionInfoViewState
    extends State<IsmChatConverstaionInfoView> {
  final conversationController = IsmChatUtility.conversationController;
  final FocusNode _participantsSearchFocusNode = FocusNode();
  final GlobalKey _participantsSearchKey = GlobalKey();

  bool _isUpdatingMute = false;

  @override
  void initState() {
    super.initState();
    _participantsSearchFocusNode.addListener(_handleParticipantsSearchFocus);
  }

  @override
  void dispose() {
    _participantsSearchFocusNode.removeListener(_handleParticipantsSearchFocus);
    _participantsSearchFocusNode.dispose();
    super.dispose();
  }

  /// Pull-to-refresh: hit conversation-details API so name, admins, members, etc. stay fresh.
  /// Completion is handled by [IsmChatPullToRefresh].
  Future<void> _onPullToRefresh(IsmChatPageController controller) async {
    await controller.getConverstaionDetails();
  }

  void _handleParticipantsSearchFocus() {
    if (_participantsSearchFocusNode.hasFocus) {
      _pinSearchBarToTop();
    }
  }

  Future<void> _pinSearchBarToTop() async {
    final searchContext = _participantsSearchKey.currentContext;
    if (searchContext == null) return;
    await Scrollable.ensureVisible(
      searchContext,
      alignment: 0.02,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  /// Prefer "First Last" for display name; fallback to username.
  String _memberDisplayName(UserDetails member) {
    final fullName =
        '${member.metaData?.firstName ?? ''} ${member.metaData?.lastName ?? ''}'
            .trim();
    return fullName.isNotEmpty ? fullName : member.userName;
  }

  /// Mute ON ⇒ `pushNotification: false` on the notifications API.
  Future<void> _onMuteNotificationsChanged(
    IsmChatPageController controller,
    bool isMuted,
  ) async {
    final conversationId = controller.conversation?.conversationId;
    if (conversationId == null || conversationId.isEmpty) return;
    setState(() => _isUpdatingMute = true);
    try {
      await conversationController.updateConversationNotifications(
        conversationId: conversationId,
        pushNotification: !isMuted,
      );
    } finally {
      if (mounted) {
        setState(() => _isUpdatingMute = false);
      }
    }
  }

  /// Same popup styling as [chat_page_header.dart] search / clear chat menu.
  Color _popupMenuBackground(IsmChatGroupInfoTheme groupTheme) =>
      IsmChatConfig.chatTheme.chatPageHeaderTheme?.popupBackgroundColor ??
      groupTheme.surfaceBackgroundColor;

  TextStyle _popupMenuLabelStyle(IsmChatGroupInfoTheme groupTheme) {
    final header = IsmChatConfig.chatTheme.chatPageHeaderTheme;
    if (header?.popupLableStyle != null) {
      return header!.popupLableStyle!;
    }
    return groupTheme.bodyTextStyle.copyWith(
      color: header?.popupLableColor ?? groupTheme.bodyTextStyle.color,
      fontWeight: FontWeight.w400,
    );
  }

  bool _isGroup(IsmChatPageController controller) =>
      controller.conversation?.isGroup ?? false;

  bool _isAdmin(IsmChatPageController controller) =>
      controller.conversation?.usersOwnDetails?.isAdmin ?? false;

  /// Opens the full-screen avatar, or the host's 1:1 profile callback.
  void _onAvatarTap(BuildContext context, IsmChatPageController controller) {
    // Let host app handle 1-1 user profile taps if provided.
    if (controller.conversation?.isGroup != true) {
      final cb = IsmChatProperties.chatPageProperties.onUserConversationInfoTap;
      if (cb != null) {
        cb.call(context, controller.conversation);
        return;
      }
    }
    // Names/URLs come from server conversation data.
    // [IsmChatProfilePicView] validates the image URL
    // before NetworkImage; [Text] is display-safe (no HTML).
    final isGroup = controller.conversation?.isGroup == true;
    final resolvedName = isGroup
        ? controller.conversation?.conversationTitle?.capitalizeFirst ?? ''
        : (() {
            final opponent = controller.conversation?.opponentDetails;
            final first = opponent?.metaData?.firstName ?? '';
            final last = opponent?.metaData?.lastName ?? '';
            final fullName = '$first $last'.trim();
            return (fullName.isNotEmpty ? fullName : (opponent?.userName ?? ''))
                    .capitalizeFirst ??
                '';
          })();
    final resolvedImageUrl = isGroup
        ? controller.conversation?.conversationImageUrl ?? ''
        : controller.conversation?.opponentDetails?.profileUrl ?? '';
    IsmChatRoute.goToRoute(
      IsmChatProfilePicView(
        userName: resolvedName.trim(),
        imageUrl: resolvedImageUrl.trim(),
      ),
    );
  }

  void _onTitleTap(BuildContext context, IsmChatPageController controller) {
    if (controller.conversation?.isGroup ?? false) {
      controller.groupTitleController.text =
          controller.conversation?.chatName ?? '';
      controller.showDialogForChangeGroupTitle();
    } else {
      final cb = IsmChatProperties.chatPageProperties.onUserConversationInfoTap;
      if (cb != null) {
        cb.call(context, controller.conversation);
      }
    }
  }

  void _openMedia(BuildContext context, bool isDocumentAllowed) {
    if (IsmChatResponsive.isWeb(context)) {
      IsmChatUtility.conversationController.isRenderChatPageaScreen =
          IsRenderChatPageScreen.coversationMediaView;
    } else {
      IsmChatRoute.goToRoute(
        IsmMedia(
          mediaList: conversationController.mediaList,
          mediaListLinks: conversationController.mediaListLinks,
          mediaListDocs: isDocumentAllowed
              ? conversationController.mediaListDocs
              : const [],
        ),
      );
    }
  }

  /// Back to the chat with in-chat search open (WhatsApp style).
  void _openSearch(BuildContext context) {
    if (!IsmChatUtility.chatPageControllerRegistered) return;
    if (IsmChatResponsive.isWeb(context)) {
      IsmChatUtility.conversationController.isRenderChatPageaScreen =
          IsRenderChatPageScreen.none;
    } else {
      Navigator.of(context).maybePop();
    }
    IsmChatUtility.chatPageController.startMessageSearch();
  }

  void _onAddMembers(BuildContext context, IsmChatPageController controller) {
    controller.participnatsEditingController.clear();
    if (IsmChatProperties.chatPageProperties.onAddGroupMembersTap != null) {
      IsmChatProperties.chatPageProperties.onAddGroupMembersTap!.call(
        context,
        controller.conversation,
      );
    } else {
      if (IsmChatResponsive.isWeb(context)) {
        IsmChatUtility.conversationController.isRenderChatPageaScreen =
            IsRenderChatPageScreen.groupEligibleView;
      } else {
        IsmChatRoute.goToRoute(const IsmChatGroupEligibleUser());
      }
    }
  }

  /// Others → profile sheet (Message / Info, plus Make / Dismiss admin and
  /// Remove from group when you are an admin); self → no tap.
  VoidCallback? _onMemberTap(
    IsmChatPageController controller,
    UserDetails member,
  ) =>
      IsmChatConfig.communicationConfig.userConfig.userId == member.userId ||
              controller.conversation?.usersOwnDetails?.memberId ==
                  member.userId
          ? null
          : () => controller.showUserProfileSheet(
                member,
                fromGroupInfo: true,
              );

  Future<void> _onClearDirectChat(IsmChatPageController controller) async {
    final conv = controller.conversation;
    await IsmChatConfirmationHelper.present(
      IsmChatConfirmationRequest(
        type: IsmChatConfirmationType.clearChatMessages,
        title: IsmChatStrings.clearAllMessages,
        body: IsmChatStrings.clearChatBody,
        conversation: conv,
        actions: [
          IsmChatConfirmationAction(
            id: IsmChatConfirmationActionId.clearChat,
            isDestructive: true,
            label: IsmChatStrings.clearChat,
            onPressed: () => controller.clearAllMessages(
              conv?.conversationId ?? '',
              fromServer:
                  IsmChatConfirmationHelper.shouldClearMessagesFromServer(conv),
            ),
          ),
        ],
      ),
    );
    IsmChatRoute.goBack();
  }

  Future<void> _onDeleteDirectChat(IsmChatPageController controller) async {
    final conv = controller.conversation;
    await IsmChatConfirmationHelper.present(
      IsmChatConfirmationRequest(
        type: IsmChatConfirmationType.deleteChat,
        title: IsmChatStrings.deleteChatTitle,
        body: IsmChatStrings.deleteChatBody,
        conversation: conv,
        actions: [
          IsmChatConfirmationAction(
            id: IsmChatConfirmationActionId.deleteChat,
            isDestructive: true,
            label: IsmChatStrings.deleteChat,
            onPressed: () => IsmChatUtility.conversationController.deleteChat(
              conv?.conversationId ?? '',
            ),
          ),
        ],
      ),
    );
    IsmChatRoute.goBack();
    IsmChatRoute.goBack();
  }

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        initState: (_) async {
          var controller = IsmChatUtility.chatPageController;

          // Seed counts from messages already in memory (avoid empty lists if
          // conversation-details API is skipped or still in flight).
          syncConversationMediaTabLists(
            conversationController,
            controller.messages,
          );

          // If conversation is provided, set it directly
          if (widget.conversation != null) {
            controller.conversation = widget.conversation;
          }

          // If conversationId is provided but conversation is not set, fetch details
          if (widget.conversationId != null &&
              widget.conversationId!.isNotEmpty &&
              widget.conversation == null) {
            // Try to get conversation from controller or database
            final existingConversation = controller.conversationController
                .getConversation(widget.conversationId!);
            if (existingConversation != null) {
              controller.conversation = existingConversation;
            } else {
              // Try to get from database
              final dbConversation = await IsmChatConfig.dbWrapper
                  ?.getConversation(widget.conversationId!);
              if (dbConversation != null) {
                controller.conversation = dbConversation;
              }
            }
          }

          // Fetch conversation details if conversation is set
          if (controller.conversation != null) {
            await controller.getConverstaionDetails();
          }
        },
        builder: (controller) {
          final groupTheme = IsmChatThemeResolver.groupInfoFromConfig(context);
          final headerTheme = IsmChatConfig.chatTheme.chatPageHeaderTheme;
          final popupLabelStyle = _popupMenuLabelStyle(groupTheme);
          final isDocumentAllowed = IsmChatProperties
              .chatPageProperties.attachments
              .contains(IsmChatAttachmentType.document);
          final tokens = IsmChatDesignTokens.of(context);
          final isGroup = _isGroup(controller);
          final isAdmin = _isAdmin(controller);
          final hostSection = isGroup
              ? IsmChatProperties.chatPageProperties.groupInfoSectionBuilder
                  ?.call(context, controller.conversation!)
              : null;
          final danger = groupTheme.destructiveColor ?? tokens.danger;
          final canSearch = IsmChatProperties.chatPageProperties.features
              .contains(IsmChatFeature.searchMessage);
          final opponentIdentifier =
              (controller.conversation?.opponentDetails?.userIdentifier ?? '')
                  .trim();
          return Scaffold(
            backgroundColor: groupTheme.scaffoldBackgroundColor,
            appBar: IsmChatAppBar(
              height: IsmChatDimens.fiftyFive,
              onBack: !IsmChatResponsive.isWeb(context)
                  ? null
                  : () {
                      IsmChatUtility
                              .conversationController.isRenderChatPageaScreen =
                          IsRenderChatPageScreen.none;
                    },
              title: Text(
                controller.conversation?.isGroup ?? false
                    ? IsmChatStrings.groupInfo
                    : IsmChatStrings.profileInfo,
                // App bar uses header/primary background — not [groupTheme]
                // body colors. Match other [IsmChatAppBar] screens (e.g. user_info).
                style: headerTheme?.titleStyle ?? IsmChatStyles.w600White18,
              ),
              action: [
                if (controller.conversation?.isGroup ?? false)
                  Padding(
                    padding: EdgeInsets.only(
                        right: IsmChatDimens.five, top: IsmChatDimens.two),
                    child: PopupMenuButton(
                      color: _popupMenuBackground(groupTheme),
                      shape: headerTheme?.popupShape,
                      shadowColor: headerTheme?.popupshadowColor,
                      icon: Icon(
                        Icons.more_vert,
                        color:
                            headerTheme?.iconColor ?? groupTheme.menuIconColor,
                      ),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 1,
                          child: Row(
                            children: [
                              IsmChatProperties.conversationInfoAssets
                                      .changeGroupTitleIcon ??
                                  Icon(
                                    Icons.edit,
                                    color: headerTheme?.iconColor ??
                                        groupTheme.menuIconColor,
                                  ),
                              IsmChatDimens.boxWidth8,
                              Text(
                                IsmChatStrings.changeGroupTitle,
                                style: popupLabelStyle,
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 2,
                          child: Row(
                            children: [
                              IsmChatProperties.conversationInfoAssets
                                      .changeGroupImageIcon ??
                                  Icon(
                                    Icons.photo,
                                    color: headerTheme?.iconColor ??
                                        groupTheme.menuIconColor,
                                  ),
                              IsmChatDimens.boxWidth8,
                              Text(
                                IsmChatStrings.changeGroupPhoto,
                                style: popupLabelStyle,
                              ),
                            ],
                          ),
                        ),
                      ],
                      elevation: 2,
                      onSelected: (value) {
                        if (value == 1) {
                          controller.showDialogForChangeGroupTitle();
                        } else {
                          controller.showDialogForChangeGroupProfile();
                        }
                      },
                    ),
                  ),
              ],
            ),
            // Keep participants list visible while typing in search.
            resizeToAvoidBottomInset: true,
            body: SafeArea(
              // Pull-to-refresh → [IsmChatPageController.getConverstaionDetails].
              // The refresher needs a scrollable child; a fixed [Column] with a
              // shrink-wrapped participants [ListView] overflowed on long groups
              // (and when the search field opens the keyboard).
              child: IsmChatPullToRefresh(
                enablePullUp: false,
                onRefresh: () => _onPullToRefresh(controller),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  // Always scrollable, so a short page can still be pulled.
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(
                    IsmChatDesignTokens.gutter,
                    24,
                    IsmChatDesignTokens.gutter,
                    32,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          IsmChatInfoHeader(
                            avatar: IsmChatTapHandler(
                              onTap: isGroup
                                  ? controller.showDialogForChangeGroupProfile
                                  : null,
                              child: Stack(
                                alignment: Alignment.bottomRight,
                                children: [
                                  IsmChatTapHandler(
                                    onTap: () =>
                                        _onAvatarTap(context, controller),
                                    child: IsmChatConversationCardProfileImage(
                                      conversation: controller.conversation,
                                      dimensions: 112,
                                      fallbackUrl:
                                          controller.conversation?.profileUrl ??
                                              '',
                                      displayName: controller.conversation
                                          ?.chatName.capitalizeFirst,
                                    ),
                                  ),
                                  if (isGroup)
                                    // App override: IsmChatConversationInfoProperties.groupProfileEditIcon
                                    IsmChatProperties.conversationInfoAssets
                                            .groupProfileEditIcon ??
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: tokens.accent,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: groupTheme
                                                  .scaffoldBackgroundColor,
                                              width: 2.5,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.camera_alt_rounded,
                                            size: 16,
                                            color: tokens.onAccent,
                                          ),
                                        ),
                                ],
                              ),
                            ),
                            title: controller.conversation?.chatName ?? '',
                            titleStyle: groupTheme.primaryTitleTextStyle,
                            onTitleTap: () => _onTitleTap(context, controller),
                            subtitle:
                                !isGroup && GetUtils.isEmail(opponentIdentifier)
                                    ? opponentIdentifier
                                    : null,
                            subtitleStyle: groupTheme.secondaryTextStyle,
                            caption: isGroup
                                ? '${IsmChatStrings.groupLabel} · ${controller.conversation?.membersCount} ${IsmChatStrings.participants}'
                                : null,
                            captionStyle: groupTheme.secondaryTextStyle,
                            actions: [
                              if (canSearch)
                                IsmChatInfoAction(
                                  icon: Icons.search_rounded,
                                  label: IsmChatStrings.search,
                                  backgroundColor:
                                      groupTheme.surfaceBackgroundColor,
                                  onTap: () => _openSearch(context),
                                ),
                              // Host quick actions (e.g. Voice / Video) from
                              // [IsmChatPageProperties.userProfileActionsBuilder],
                              // same as Contact Info, for 1:1 chats.
                              if (!isGroup &&
                                  controller.conversation?.opponentDetails !=
                                      null)
                                for (final action in IsmChatProperties
                                        .chatPageProperties
                                        .userProfileActionsBuilder
                                        ?.call(
                                      context,
                                      controller
                                          .conversation!.opponentDetails!,
                                      controller.conversation,
                                    ) ??
                                    const <IsmChatProfileAction>[])
                                  IsmChatInfoAction(
                                    iconWidget: action.icon,
                                    label: action.label,
                                    backgroundColor:
                                        groupTheme.surfaceBackgroundColor,
                                    onTap: action.onTap,
                                  ),
                              // Group: host quick actions (e.g. group call).
                              // Adding members lives in the participants list.
                              if (isGroup && controller.conversation != null)
                                for (final action in IsmChatProperties
                                        .chatPageProperties
                                        .groupInfoActionsBuilder
                                        ?.call(
                                      context,
                                      controller.conversation!,
                                    ) ??
                                    const <IsmChatProfileAction>[])
                                  IsmChatInfoAction(
                                    iconWidget: action.icon,
                                    label: action.label,
                                    backgroundColor:
                                        groupTheme.surfaceBackgroundColor,
                                    onTap: action.onTap,
                                  ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          if (!isGroup &&
                              IsmChatProperties.conversationProperties
                                      .opponentSubTitle !=
                                  null) ...[
                            IsmChatSectionCard(
                              color: groupTheme.surfaceBackgroundColor,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: IsmChatDesignTokens.gutter,
                                    vertical: 14,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        IsmChatStrings.aboutMe.toUpperCase(),
                                        style: groupTheme.captionTextStyle,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        IsmChatProperties.conversationProperties
                                                .opponentSubTitle
                                                ?.call(
                                                    context,
                                                    controller.conversation
                                                        ?.resolvedOpponentDetails) ??
                                            '',
                                        style: groupTheme.bodyTextStyle,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                          ],
                          // Media + mute in one card.
                          IsmChatSectionCard(
                            color: groupTheme.surfaceBackgroundColor,
                            dividerColor: groupTheme.dividerColor,
                            dividerIndent:
                                IsmChatSettingsTile.iconDividerIndent,
                            children: [
                              Obx(() {
                                final mediaLinksDocsCount =
                                    conversationController.mediaList.length +
                                        conversationController
                                            .mediaListLinks.length +
                                        (isDocumentAllowed
                                            ? conversationController
                                                .mediaListDocs.length
                                            : 0);
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IsmChatSettingsTile(
                                      // App override: IsmChatConversationInfoProperties.conversationMediaIcon
                                      leading: IsmChatProperties
                                          .conversationInfoAssets
                                          .conversationMediaIcon,
                                      icon: Icons.photo_library_outlined,
                                      title: isDocumentAllowed
                                          ? IsmChatStrings.mediaLinksAndDocs
                                          : IsmChatStrings.mediaLinks,
                                      titleStyle:
                                          groupTheme.sectionTitleTextStyle,
                                      value: '$mediaLinksDocsCount',
                                      valueStyle: groupTheme.metaTextStyle,
                                      showChevron: true,
                                      chevronColor: groupTheme.actionIconColor,
                                      onTap: () => _openMedia(
                                          context, isDocumentAllowed),
                                    ),
                                    IsmChatMediaStrip(
                                      media: conversationController.mediaList
                                          .toList(),
                                      onTap: controller.tapForMediaPreview,
                                    ),
                                  ],
                                );
                              }),
                              IsmChatSettingsTile(
                                icon: Icons.notifications_off_outlined,
                                title: IsmChatStrings.muteNotifications,
                                titleStyle: groupTheme.sectionTitleTextStyle,
                                onTap: _isUpdatingMute
                                    ? null
                                    : () => _onMuteNotificationsChanged(
                                          controller,
                                          controller.conversation
                                                  ?.isPushNotificationEnabled ??
                                              true,
                                        ),
                                trailing: Switch.adaptive(
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  value: !(controller.conversation
                                          ?.isPushNotificationEnabled ??
                                      true),
                                  activeTrackColor:
                                      IsmChatConfig.chatTheme.primaryColor,
                                  onChanged: _isUpdatingMute
                                      ? null
                                      : (isMuted) =>
                                          _onMuteNotificationsChanged(
                                            controller,
                                            isMuted,
                                          ),
                                ),
                              ),
                              if (IsmChatProperties.chatPageProperties.features
                                      .contains(
                                          IsmChatFeature.chageWallpaper) &&
                                  (controller.conversation?.conversationId
                                          ?.isNotEmpty ??
                                      false))
                                IsmChatSettingsTile(
                                  // App override: IsmChatConversationInfoAssets.wallpaperIcon
                                  leading: IsmChatProperties
                                      .conversationInfoAssets.wallpaperIcon,
                                  icon: Icons.wallpaper_outlined,
                                  title: IsmChatStrings.wallpaper,
                                  titleStyle: groupTheme.sectionTitleTextStyle,
                                  showChevron: true,
                                  chevronColor: groupTheme.actionIconColor,
                                  onTap: controller.addWallpaper,
                                ),
                            ],
                          ),
                          if (isGroup) ...[
                            IsmChatSectionHeader(
                              title:
                                  '${controller.conversation?.membersCount} ${IsmChatStrings.participants}',
                              style: groupTheme.captionTextStyle,
                            ),
                            // Participants search + list in one card.
                            IsmChatSectionCard(
                              key: _participantsSearchKey,
                              color: groupTheme.surfaceBackgroundColor,
                              dividerColor: groupTheme.dividerColor,
                              dividerIndent: _MemberRow.dividerIndent,
                              children: [
                                IsmChatInputField(
                                  autofocus: false,
                                  focusNode: _participantsSearchFocusNode,
                                  hint: IsmChatStrings.searchParticipantsHint,
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    12,
                                    12,
                                    10,
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  borderRadius: 12,
                                  fillColor: groupTheme.searchFillColor,
                                  hintStyle: groupTheme.searchHintTextStyle,
                                  cursorColor:
                                      IsmChatConfig.chatTheme.primaryColor,
                                  style: groupTheme.inputTextStyle,
                                  controller:
                                      controller.participnatsEditingController,
                                  suffixIcon: controller
                                          .participnatsEditingController
                                          .text
                                          .isNotEmpty
                                      ? IsmChatTapHandler(
                                          onTap: () {
                                            controller
                                              ..participnatsEditingController
                                                  .clear()
                                              ..onGroupSearch('')
                                              ..update();
                                          },
                                          child: Icon(
                                            Icons.close_rounded,
                                            color: groupTheme.searchIconColor,
                                          ),
                                        )
                                      : Icon(
                                          Icons.search_rounded,
                                          color: groupTheme.searchIconColor,
                                        ),
                                  onChanged: (query) {
                                    controller
                                      ..onGroupSearch(query)
                                      ..update();
                                  },
                                ),
                                if (isAdmin)
                                  IsmChatSettingsTile(
                                    icon: Icons.person_add_alt_1_rounded,
                                    title: IsmChatStrings.addParticioants,
                                    titleStyle: groupTheme
                                        .listTileTitleTextStyle
                                        .copyWith(color: tokens.accent),
                                    minHeight:
                                        IsmChatDesignTokens.avatarRowHeight,
                                    onTap: () =>
                                        _onAddMembers(context, controller),
                                  ),
                                for (final member in controller.groupMembers)
                                  _MemberRow(
                                    key: ValueKey(member.userId),
                                    member: member,
                                    title: IsmChatConfig.communicationConfig
                                                .userConfig.userId ==
                                            member.userId
                                        ? IsmChatStrings.you
                                        : _memberDisplayName(member),
                                    avatarName: _memberDisplayName(member)
                                            .capitalizeFirst ??
                                        '',
                                    groupTheme: groupTheme,
                                    showMenu: !member.isAdmin && isAdmin,
                                    onTap: _onMemberTap(controller, member),
                                  ),
                              ],
                            ),
                            if (hostSection != null) ...[
                              const SizedBox(height: 24),
                              hostSection,
                            ],
                            const SizedBox(height: 24),
                            IsmChatSectionCard(
                              color: groupTheme.surfaceBackgroundColor,
                              dividerColor: groupTheme.dividerColor,
                              dividerIndent:
                                  IsmChatSettingsTile.iconDividerIndent,
                              children: [
                                IsmChatSettingsTile(
                                  // App override: IsmChatConversationInfoProperties.clearChatIcon
                                  leading: IsmChatProperties
                                      .conversationInfoAssets.clearChatIcon,
                                  icon: Icons.clear_all_rounded,
                                  title: IsmChatStrings.clearChat,
                                  titleStyle: groupTheme.bodyTextStyle,
                                  onTap: controller
                                      .showDialogForClearChatAndDeleteGroup,
                                ),
                                IsmChatSettingsTile(
                                  // App override: IsmChatConversationInfoProperties.exitGroupIcon
                                  leading: IsmChatProperties
                                      .conversationInfoAssets.exitGroupIcon,
                                  icon: Icons.logout_rounded,
                                  title: IsmChatStrings.exitGroup,
                                  titleStyle: groupTheme.bodyTextStyle,
                                  destructive: true,
                                  destructiveColor: danger,
                                  onTap: controller.showDialogExitButton,
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                IsmChatDesignTokens.gutter,
                                12,
                                IsmChatDesignTokens.gutter,
                                0,
                              ),
                              child: Text(
                                '${IsmChatStrings.createdOn} ${controller.conversation?.createdAt?.toLastMessageTimeString} ${IsmChatStrings.by} ${controller.conversation?.createdByUserName}',
                                style: groupTheme.captionTextStyle
                                    .copyWith(letterSpacing: 0),
                                textAlign: TextAlign.start,
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 24),
                            IsmChatSectionCard(
                              color: groupTheme.surfaceBackgroundColor,
                              dividerColor: groupTheme.dividerColor,
                              dividerIndent:
                                  IsmChatSettingsTile.iconDividerIndent,
                              children: [
                                IsmChatSettingsTile(
                                  // App override: IsmChatConversationInfoProperties.clearChatIcon
                                  leading: IsmChatProperties
                                      .conversationInfoAssets.clearChatIcon,
                                  icon: Icons.clear_all_rounded,
                                  title: IsmChatStrings.clearChat,
                                  titleStyle: groupTheme.bodyTextStyle,
                                  destructive: true,
                                  destructiveColor: danger,
                                  onTap: () => _onClearDirectChat(controller),
                                ),
                                IsmChatSettingsTile(
                                  // App override: IsmChatConversationInfoProperties.deleteChatIcon
                                  leading: IsmChatProperties
                                      .conversationInfoAssets.deleteChatIcon,
                                  icon: Icons.delete_outline_rounded,
                                  title: IsmChatStrings.deleteChat,
                                  titleStyle: groupTheme.bodyTextStyle,
                                  destructive: true,
                                  destructiveColor: danger,
                                  onTap: () => _onDeleteDirectChat(controller),
                                ),
                                if (controller.conversation
                                            ?.isOpponentDetailsEmpty ==
                                        false &&
                                    controller.conversation?.isSelfChat != true)
                                  IsmChatSettingsTile(
                                    // App override: IsmChatConversationInfoProperties.blockUserIcon
                                    leading: IsmChatProperties
                                        .conversationInfoAssets.blockUserIcon,
                                    icon: Icons.block_rounded,
                                    title:
                                        '${controller.conversation?.isBlockedByMe == true ? IsmChatStrings.unblock : IsmChatStrings.block} ${controller.conversation?.chatName ?? ''}',
                                    titleStyle: groupTheme.bodyTextStyle,
                                    destructive: true,
                                    destructiveColor: danger,
                                    onTap: () async {
                                      await controller.handleBlockUnblock(true);
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ).withUnfocusGestureDetctor(context);
        },
      );
}

/// Participant row: 40px avatar, name / username, admin pill or menu hint.
class _MemberRow extends StatelessWidget {
  const _MemberRow({
    super.key,
    required this.member,
    required this.title,
    required this.avatarName,
    required this.groupTheme,
    required this.showMenu,
    required this.onTap,
  });

  final UserDetails member;
  final String title;
  final String avatarName;
  final IsmChatGroupInfoTheme groupTheme;
  final bool showMenu;
  final VoidCallback? onTap;

  static const double _avatar = 40;
  static const double dividerIndent = IsmChatDesignTokens.gutter + _avatar + 12;

  @override
  Widget build(BuildContext context) {
    final tokens = IsmChatDesignTokens.of(context);
    return InkWell(
      onTap: onTap,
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
                    name: avatarName,
                    dimensions: _avatar,
                  ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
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
              else if (showMenu)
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
