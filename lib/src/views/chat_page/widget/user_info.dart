import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Contact / opponent profile from a chat ([IsmChatUserInfo]).
///
/// Uses [IsmChatThemeResolver.profileFromConfig]; omit [IsmChatThemeData.profileTheme]
/// in app config for SDK light/dark defaults.
class IsmChatUserInfo extends StatefulWidget {
  const IsmChatUserInfo({
    super.key,
    required this.user,
    required this.conversationId,
    required this.fromMessagePage,
  });

  final UserDetails? user;
  final String conversationId;
  final bool fromMessagePage;

  @override
  State<IsmChatUserInfo> createState() => _IsmChatUserInfoState();
}

class _IsmChatUserInfoState extends State<IsmChatUserInfo> {
  List<IsmChatMessageModel> mediaList = [];
  List<IsmChatMessageModel> mediaListLinks = [];
  List<IsmChatMessageModel> mediaListDocs = [];

  final conversationController = IsmChatUtility.conversationController;
  bool isUserBlock = false;
  // Get.arguments is global GetX state; a non-map value from a host route
  // used to throw while this State was being constructed.
  final Map<String, dynamic> argument = Get.arguments is Map<String, dynamic>
      ? Get.arguments as Map<String, dynamic>
      : <String, dynamic>{};

  @override
  void initState() {
    super.initState();
    if (widget.conversationId.isNotEmpty) {
      // Try to load from chat page controller first (fastest - already in memory)
      loadMessagesFromController();
      // Then load from local DB (fast)
      getMessagesFromLocal();
    }
    if (!conversationController.blockUsers.isNullOrEmpty) {
      isUserBlock = conversationController.blockUsers
          .any((e) => e.userId == widget.user?.userId);
    }
  }

  List<IsmChatMessageModel> _mediaTabListFrom(
    Iterable<IsmChatMessageModel> messages,
  ) =>
      expandMediaGalleryItems(
        messages.where((e) => e.contributesToConversationMediaTab),
        includeAudio: true,
      );

  List<IsmChatMessageModel> _docsTabListFrom(
    Iterable<IsmChatMessageModel> messages,
  ) =>
      expandDocsGalleryItems(
        messages.where((e) => e.contributesToConversationDocsTab),
      );

  void _applyMediaTabListsFromMessages(Iterable<IsmChatMessageModel> messages) {
    mediaList = _mediaTabListFrom(messages);
    mediaListLinks = messages
        .where((e) => e.customType == IsmChatCustomMessageType.link)
        .toList();
    mediaListDocs = _docsTabListFrom(messages);
  }

  /// Loads media messages from chat page controller if conversation is already loaded (fastest)
  void loadMessagesFromController() {
    if (IsmChatUtility.chatPageControllerRegistered) {
      final chatController = IsmChatUtility.chatPageController;
      if (chatController.conversation?.conversationId ==
              widget.conversationId &&
          chatController.messages.isNotEmpty) {
        // Use messages already loaded in memory
        _applyMediaTabListsFromMessages(chatController.messages);
        if (mounted) {
          setState(() {});
        }
      }
    }
  }

  /// Loads media messages from local database (fast)
  void getMessagesFromLocal() async {
    // If we already have data from controller, skip DB load
    if (mediaList.isNotEmpty ||
        mediaListLinks.isNotEmpty ||
        mediaListDocs.isNotEmpty) {
      return;
    }

    var messages =
        await IsmChatConfig.dbWrapper?.getMessage(widget.conversationId);
    if (messages != null && messages.isNotEmpty) {
      if (mounted) {
        setState(() {
          _applyMediaTabListsFromMessages(messages.values);
        });
      }
    } else {
      // If local DB has no data, fetch from API
      await getMessagesFromAPI();
    }
  }

  /// Fetches media messages from API if local count is 0
  Future<void> getMessagesFromAPI() async {
    try {
      // Use chat page view model to fetch messages from API
      final chatPageViewModel = IsmChatPageViewModel(IsmChatPageRepository());

      // Fetch all messages for the conversation (with large limit)
      final allMessages = await chatPageViewModel.getChatMessages(
        conversationId: widget.conversationId,
        limit: 1000, // Large limit to get all messages
        skip: 0,
        isLoading: false,
      );

      if (allMessages.isNotEmpty && mounted) {
        // Filter messages by custom type
        setState(() {
          _applyMediaTabListsFromMessages(allMessages);
        });
      }
    } catch (e) {
      IsmChatLog.error('Error fetching media messages from API: $e');
    }
  }

  bool get _isDocumentAllowed =>
      IsmChatProperties.chatPageProperties.attachments
          .contains(IsmChatAttachmentType.document);

  void _openMedia(BuildContext context) {
    if (IsmChatResponsive.isWeb(context)) {
      conversationController.mediaList = mediaList;
      conversationController.mediaListDocs = mediaListDocs;
      conversationController.mediaListLinks = mediaListLinks;
      conversationController.isRenderChatPageaScreen =
          IsRenderChatPageScreen.coversationMediaView;
    } else {
      IsmChatRoute.goToRoute(
        IsmMedia(
          mediaList: mediaList,
          mediaListLinks: mediaListLinks,
          mediaListDocs: _isDocumentAllowed ? mediaListDocs : const [],
        ),
      );
    }
  }

  /// Search is offered only when this profile was opened from its own chat.
  bool _canSearch(IsmChatPageController controller) =>
      widget.fromMessagePage &&
      widget.conversationId.isNotEmpty &&
      controller.conversation?.conversationId == widget.conversationId &&
      IsmChatProperties.chatPageProperties.features
          .contains(IsmChatFeature.searchMessage);

  /// Back to the chat with in-chat search open (WhatsApp style).
  void _openSearch(BuildContext context) {
    if (!IsmChatUtility.chatPageControllerRegistered) return;
    if (IsmChatResponsive.isWeb(context)) {
      conversationController.isRenderChatPageaScreen =
          IsRenderChatPageScreen.none;
    } else {
      Navigator.of(context).maybePop();
    }
    IsmChatUtility.chatPageController.startMessageSearch();
  }

  Future<void> _openChat(IsmChatPageController controller) async {
    IsmChatUtility.showLoader();
    final chatController = IsmChatUtility.chatPageController;
    final opponentId = widget.user?.userId ?? '';
    final targetConversationId = widget.conversationId.isNotEmpty
        ? widget.conversationId
        : conversationController.getConversationId(
            opponentId,
          );
    final activeConversation = chatController.conversation ??
        conversationController.currentConversation;
    final currentConversationId = activeConversation?.conversationId ?? '';
    final isOnGroupChat = activeConversation?.isGroup ?? false;
    final currentOpponentId =
        isOnGroupChat ? null : activeConversation?.opponentDetails?.userId;

    // Reuse the current chat route when possible:
    // - Group info → Message always leaves the group chat.
    // - Never-DM users have target id '' — do not treat '' == ''
    //   as "same conversation" while still on a group.
    // - If switching to another conversation from profile, resolve
    //   the cached conversation by conversationId (not userId) and
    //   let chat-page [startInit] handle the reload.
    final switchingChat = isOnGroupChat ||
        targetConversationId != currentConversationId ||
        (opponentId.isNotEmpty && currentOpponentId != opponentId);

    if (switchingChat) {
      IsmChatConversationModel? conversationModel;
      if (targetConversationId.isNotEmpty) {
        conversationModel = await IsmChatConfig.dbWrapper
            ?.getConversation(targetConversationId);
      }
      conversationModel ??= IsmChatConversationModel(
        messagingDisabled: false,
        isGroup: false,
        opponentDetails: widget.user,
        unreadMessagesCount: 0,
        lastMessageDetails: null,
        lastMessageSentAt: 0,
        membersCount: 1,
        conversationId:
            targetConversationId.isEmpty ? null : targetConversationId,
      );

      await conversationController.updateLocalConversation(conversationModel);
      chatController
        ..setRebindConversationId(targetConversationId)
        ..markProfileMessageRebindPending()
        ..isMessagesLoading = true;
    }
    if (widget.fromMessagePage) {
      IsmChatRoute.goBack();
    } else {
      IsmChatRoute.goBack();
      IsmChatRoute.goBack();
    }

    IsmChatUtility.closeLoader();
    controller.closeOverlay();
    // When switching chats, [IsmChatPageView] restore runs
    // startInit after pop; avoid racing it with a second init.
    if (!switchingChat) {
      unawaited(
        Future.microtask(() => controller.startInit()),
      );
    }
  }

  Future<void> _toggleBlock() async {
    final chatController = IsmChatUtility.chatPageController;
    await IsmChatConfirmationHelper.present(
      IsmChatConfirmationRequest(
        type: isUserBlock
            ? IsmChatConfirmationType.confirmUnblock
            : IsmChatConfirmationType.confirmBlock,
        title: isUserBlock
            ? IsmChatStrings.doWantUnBlckUser
            : IsmChatStrings.doWantBlckUser,
        body: isUserBlock
            ? IsmChatStrings.unblockUserBody
            : IsmChatStrings.blockUserBody,
        conversation: chatController.conversation,
        actions: [
          IsmChatConfirmationAction(
            id: isUserBlock
                ? IsmChatConfirmationActionId.unblock
                : IsmChatConfirmationActionId.block,
            label: isUserBlock ? IsmChatStrings.unblock : IsmChatStrings.block,
            isDestructive: !isUserBlock,
            onPressed: () {
              if (isUserBlock) {
                chatController.unblockUser(
                  opponentId: widget.user?.userId ?? '',
                  fromUser: true,
                  userBlockOrNot: isUserBlock,
                );
              } else {
                chatController.blockUser(
                  opponentId: widget.user?.userId ?? '',
                  userBlockOrNot: isUserBlock,
                );
              }
            },
          ),
        ],
      ),
    );
  }

  /// Host quick actions from [IsmChatPageProperties.userProfileActionsBuilder]
  /// (e.g. Voice / Video call), after Message / Search.
  List<Widget> _hostActions(
    BuildContext context,
    IsmChatPageController controller,
    Color? backgroundColor,
  ) {
    final actions = IsmChatProperties
            .chatPageProperties.userProfileActionsBuilder
            ?.call(context, widget.user!, controller.conversation) ??
        const <IsmChatProfileAction>[];
    return [
      for (final action in actions)
        IsmChatInfoAction(
          iconWidget: action.icon,
          label: action.label,
          backgroundColor: backgroundColor,
          onTap: action.onTap,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => GetBuilder<IsmChatPageController>(
      tag: IsmChat.i.chatPageTag,
      builder: (controller) {
        if (controller.conversation?.conversationId == widget.conversationId &&
            controller.messages.isNotEmpty) {
          _applyMediaTabListsFromMessages(controller.messages);
        }
        final mediaLinksDocsCount = mediaList.length +
            mediaListLinks.length +
            (_isDocumentAllowed ? mediaListDocs.length : 0);
        final profileTheme =
            IsmChatThemeResolver.inChatProfileFromConfig(context);
        final tokens = IsmChatDesignTokens.of(context);
        final hostTheme = IsmChatThemeResolver.hasCustomProfileTheme;
        final displayName =
            IsmChatUserProfileDisplay.title(widget.user).capitalizeFirst ?? '';
        final isSelf = IsmChatConfig.communicationConfig.userConfig.userId ==
            widget.user?.userId;

        return Scaffold(
          backgroundColor: profileTheme.scaffoldBackgroundColor,
          appBar: IsmChatAppBar(
            backgroundColor:
                IsmChatConfig.chatTheme.chatPageHeaderTheme?.backgroundColor,
            onBack: IsmChatResponsive.isWeb(context)
                ? () {
                    conversationController.isRenderChatPageaScreen =
                        IsRenderChatPageScreen.none;
                  }
                : null,
            title: Text(
              IsmChatStrings.contactInfo,
              style: IsmChatConfig.chatTheme.chatPageHeaderTheme?.titleStyle ??
                  IsmChatStyles.w600White18,
            ),
          ),
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
                        avatar: IsmChatConversationCardProfileImage(
                          conversation:
                              IsmChatUserProfileDisplay.conversationForAvatar(
                            user: widget.user,
                            conversationId: widget.conversationId,
                          ),
                          dimensions: 112,
                          fallbackUrl: widget.user?.profileUrl ?? '',
                          displayName: displayName,
                        ),
                        title: displayName,
                        titleStyle: profileTheme.primaryTextStyle.copyWith(
                          fontSize: tokens.headline.fontSize,
                          fontWeight: FontWeight.w700,
                        ),
                        subtitle:
                            IsmChatUserProfileDisplay.subtitle(widget.user),
                        subtitleStyle:
                            profileTheme.listTileSubtitleStyle.copyWith(
                          fontSize: tokens.subhead.fontSize,
                        ),
                        actions: [
                          IsmChatInfoAction(
                            icon: Icons.chat_bubble_outline_rounded,
                            label: IsmChatStrings.message,
                            backgroundColor: profileTheme.cardBackgroundColor,
                            onTap: () => _openChat(controller),
                          ),
                          if (_canSearch(controller))
                            IsmChatInfoAction(
                              icon: Icons.search_rounded,
                              label: IsmChatStrings.search,
                              backgroundColor: profileTheme.cardBackgroundColor,
                              onTap: () => _openSearch(context),
                            ),
                          if (!isSelf && widget.user != null)
                            ..._hostActions(
                              context,
                              controller,
                              profileTheme.cardBackgroundColor,
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      IsmChatSectionCard(
                        color: profileTheme.cardBackgroundColor,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IsmChatSettingsTile(
                                // App override: IsmChatConversationInfoProperties.conversationMediaIcon
                                leading: IsmChatProperties
                                    .conversationInfoAssets
                                    .conversationMediaIcon,
                                icon: Icons.photo_library_outlined,
                                title: _isDocumentAllowed
                                    ? IsmChatStrings.mediaLinksAndDocs
                                    : IsmChatStrings.mediaLinks,
                                value: '$mediaLinksDocsCount',
                                showChevron: true,
                                titleStyle: profileTheme.listTileTitleStyle,
                                valueStyle: profileTheme.listTileSubtitleStyle,
                                chevronColor: profileTheme.iconColor,
                                onTap: () => _openMedia(context),
                              ),
                              IsmChatMediaStrip(
                                media: mediaList,
                                onTap: controller.tapForMediaPreview,
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (!isSelf) ...[
                        const SizedBox(height: 16),
                        IsmChatSectionCard(
                          color: profileTheme.cardBackgroundColor,
                          children: [
                            IsmChatSettingsTile(
                              icon: Icons.block_rounded,
                              title:
                                  '${isUserBlock ? IsmChatStrings.unblock : IsmChatStrings.block} $displayName'
                                      .trim(),
                              destructive: true,
                              destructiveColor:
                                  hostTheme ? IsmChatColors.redColor : null,
                              titleStyle: profileTheme.listTileTitleStyle,
                              onTap: _toggleBlock,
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
        );
      });
}
