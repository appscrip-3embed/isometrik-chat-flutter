import 'dart:async';

import 'package:custom_will_pop_scope/custom_will_pop_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Main chat page view widget that displays the conversation interface.
///
/// This widget manages the chat page lifecycle, handles app state changes,
/// and provides navigation controls. It supports both Android and iOS platforms
/// with platform-specific gesture handling.
///
/// The [viewTag] parameter is optional and used for multiple chat page instances.
class IsmChatPageView extends StatefulWidget {
  const IsmChatPageView({
    super.key,
    this.viewTag,
  });

  final String? viewTag;

  /// Whether this chat page is the visible page, not covered by another page.
  ///
  /// [ModalRoute.isCurrent] is false for both a full page on top *and* a
  /// popup (reaction sheet, attachment sheet, dialog). Popups do not drive
  /// [ModalRoute.secondaryAnimation] (`PageRoute.canTransitionTo` is false for
  /// [PopupRoute]); a full page on top does.
  ///
  /// Going from `false` back to `true` runs the return-to-chat restore path.
  @visibleForTesting
  static bool isShownAsTopPage({
    required bool isCurrentRoute,
    required AnimationStatus? secondaryAnimationStatus,
  }) {
    if (isCurrentRoute) {
      return true;
    }
    return secondaryAnimationStatus == null ||
        secondaryAnimationStatus == AnimationStatus.dismissed;
  }

  /// Whether this chat page's list should keep
  /// [IsmChatPageController.messagesScrollController].
  ///
  /// Chat pages with the same [viewTag] share one controller, so a chat page
  /// pushed above this one has to take it over. Any other page (media
  /// preview, message info, profiles, pickers) must leave it attached:
  /// detaching and re-attaching creates a new [ScrollPosition] at offset 0,
  /// which the reverse list shows as "jump to latest message".
  @visibleForTesting
  static bool shouldAttachMessagesScrollController({
    required bool isShownAsTopPage,
    required bool hasChatPageAbove,
  }) =>
      isShownAsTopPage || !hasChatPageAbove;

  /// Whether becoming the current route again has to reload this chat.
  ///
  /// [ModalRoute.isCurrent] also flips for popups opened over the chat (reaction
  /// list, attachment sheet, dialogs). Reloading for those replaces
  /// [IsmChatPageController.messages] and rebuilds the list, which drops the
  /// reader's scroll position, so only reload when the shared controller no
  /// longer points at this route's chat or a rebind to another chat is pending.
  @visibleForTesting
  static bool shouldReloadOnBecomingCurrent({
    required String openedConversationId,
    required String currentConversationId,
    required String? rebindConversationId,
  }) {
    // Includes '' for profile → Message to a user with no existing 1:1 yet.
    if (rebindConversationId != null) {
      return true;
    }
    if (openedConversationId.isEmpty) {
      return false;
    }
    return currentConversationId != openedConversationId;
  }

  @override
  State<IsmChatPageView> createState() => _IsmChatPageViewState();
}

class _IsmChatPageViewState extends State<IsmChatPageView>
    with WidgetsBindingObserver {
  /// Mounted chat pages, oldest first. Routes mount in push order, so a page
  /// later in this list with the same [IsmChatPageView.viewTag] sits above.
  static final List<_IsmChatPageViewState> _mountedPages = [];

  /// Conversation this route was opened for. Used when returning from a stacked
  /// chat page so the shared GetX controller can rebind to this chat.
  String _openedConversationId = '';

  bool _wasCurrentRoute = true;

  bool _rebuildScheduled = false;

  bool get _hasChatPageAbove {
    final index = _mountedPages.indexOf(this);
    if (index < 0) return false;
    for (var i = index + 1; i < _mountedPages.length; i++) {
      if (_mountedPages[i].widget.viewTag == widget.viewTag) return true;
    }
    return false;
  }

  /// Lets the other chat pages on this controller re-decide scroll-controller
  /// ownership. Deferred because this runs from initState / dispose, where
  /// setState on another element is not allowed.
  void _notifySiblingChatPages() {
    for (final page in _mountedPages) {
      if (!identical(page, this) && page.widget.viewTag == widget.viewTag) {
        page._scheduleRebuild();
      }
    }
  }

  void _scheduleRebuild() {
    if (_rebuildScheduled) return;
    _rebuildScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rebuildScheduled = false;
      if (mounted) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    _mountedPages.add(this);
    _notifySiblingChatPages();
    WidgetsBinding.instance.addObserver(this);
    // Assignment is build-safe in the [IsmChat.i.chatPageTag] setter
    // (skip equal / defer Rx notify). Do not write raw Rx here — conversation
    // list Obx would markNeedsBuild while this route is still mounting.
    IsmChat.i.chatPageTag = widget.viewTag;
    if (!IsmChatUtility.chatPageControllerRegistered) {
      IsmChatPageBinding().dependencies();
    }
    if (IsmChatUtility.conversationControllerRegistered) {
      _openedConversationId =
          IsmChatUtility.conversationController.currentConversationId;
    }
    // The GetX chat controller outlives this route (pop/push reuse). Reload
    // messages every time the chat page is opened — not only on first onInit.
    unawaited(_bootstrapChatPage());
  }

  Future<void> _bootstrapChatPage() async {
    if (!IsmChatUtility.chatPageControllerRegistered) return;
    final controller = IsmChatUtility.chatPageController;
    await controller.startInit();
    if (!mounted) return;
    final loadedId = controller.conversation?.conversationId ??
        (IsmChatUtility.conversationControllerRegistered
            ? IsmChatUtility.conversationController.currentConversationId
            : '');
    if (loadedId.isNotEmpty) {
      _openedConversationId = loadedId;
    }
  }

  /// When a stacked *page* above this chat is popped, re-attach state.
  /// Popups (sheets/dialogs) never hide the chat, so they must not run this
  /// restore path.
  void _handleRouteVisibility(bool isShownAsTopPage) {
    if (isShownAsTopPage && !_wasCurrentRoute) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_restoreChatAfterReturningToStack().then((reloaded) async {
          if (!mounted || !IsmChatUtility.chatPageControllerRegistered) return;
          if (reloaded) _jumpToLatestMessage();
          await IsmChatUtility.chatPageController
              .syncComposerDraftWithConversation();
        }));
      });
    }
    _wasCurrentRoute = isShownAsTopPage;
  }

  /// The list keeps its scroll position while other pages cover it, so a
  /// reload (possibly of another chat) has to bring the reader back to the
  /// latest message explicitly.
  void _jumpToLatestMessage() {
    final scrollController =
        IsmChatUtility.chatPageController.messagesScrollController;
    if (scrollController.positions.length != 1) return;
    if (scrollController.position.pixels != 0) {
      scrollController.jumpTo(0);
    }
  }

  /// Returns whether the message list was reloaded.
  Future<bool> _restoreChatAfterReturningToStack() async {
    if (!IsmChatUtility.chatPageControllerRegistered) return false;
    final controller = IsmChatUtility.chatPageController;

    // Profile "Message" may intentionally rebind this same page to another chat.
    final rebindId = controller.consumeRebindConversationId();
    final profileMessagePending =
        controller.consumeProfileMessageRebindPending();
    if (rebindId != null || profileMessagePending) {
      final effectiveRebindId = rebindId ?? '';
      _openedConversationId = effectiveRebindId;
      // Stacked chats can leave this flag stuck mid-request; unlock scroll-up loads.
      controller.canCallCurrentApi = false;

      if (effectiveRebindId.isEmpty) {
        // New 1:1 — [IsmChatUserInfo] already called [updateLocalConversation].
        // Do not restore the previous group id from Hive.
        await controller.startInit();
        return true;
      }

      final currentId = controller.conversation?.conversationId ?? '';
      if (currentId == effectiveRebindId) {
        await controller.getMessagesFromDB(effectiveRebindId);
        controller.isMessagesLoading = false;
        return true;
      }

      final cached =
          await IsmChatConfig.dbWrapper?.getConversation(effectiveRebindId);
      if (!mounted || !IsmChatUtility.chatPageControllerRegistered) {
        return false;
      }

      if (cached != null && IsmChatUtility.conversationControllerRegistered) {
        await IsmChatUtility.conversationController
            .updateLocalConversation(cached);
      }
      if (!mounted || !IsmChatUtility.chatPageControllerRegistered) {
        return false;
      }
      await controller.getMessagesFromDB(effectiveRebindId);
      controller.isMessagesLoading = false;
      return true;
    }

    // Stacked chats can leave this flag stuck mid-request; unlock scroll-up loads.
    controller.canCallCurrentApi = false;

    final openedId = _openedConversationId;
    final currentId = controller.conversation?.conversationId ?? '';
    final activeConversation = controller.conversation ??
        (IsmChatUtility.conversationControllerRegistered
            ? IsmChatUtility.conversationController.currentConversation
            : null);
    // Safety net: profile already switched to a new 1:1 but rebind was missed.
    if (openedId.isNotEmpty &&
        (activeConversation?.isGroup != true) &&
        (activeConversation?.conversationId.isNullOrEmpty ?? true) &&
        (activeConversation?.opponentDetails?.userId.isNotEmpty ?? false)) {
      _openedConversationId = '';
      await controller.startInit();
      return true;
    }
    if (!IsmChatPageView.shouldReloadOnBecomingCurrent(
      openedConversationId: openedId,
      currentConversationId: currentId,
      rebindConversationId: rebindId,
    )) {
      return false;
    }

    if (currentId == openedId) {
      // Same conversation: refresh list so pagination skip matches local history.
      await controller.getMessagesFromDB(openedId);
      controller.isMessagesLoading = false;
      return true;
    }

    final cached = await IsmChatConfig.dbWrapper?.getConversation(openedId);
    if (!mounted || !IsmChatUtility.chatPageControllerRegistered) {
      return false;
    }

    if (cached != null && IsmChatUtility.conversationControllerRegistered) {
      await IsmChatUtility.conversationController
          .updateLocalConversation(cached);
    }
    if (!mounted || !IsmChatUtility.chatPageControllerRegistered) {
      return false;
    }
    await controller.getMessagesFromDB(openedId);
    controller.isMessagesLoading = false;
    return true;
  }

  @override
  void dispose() {
    _mountedPages.remove(this);
    _notifySiblingChatPages();
    IsmChat.i.chatPageTag = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Handles app lifecycle state changes to manage MQTT connection and message synchronization.
  ///
  /// When the app resumes:
  /// - Sets MQTT controller background state to false
  /// - Fetches new messages from API that arrived while in background
  /// - Fetches message status updates
  /// - Marks all messages as read
  ///
  /// When the app is paused:
  /// - Sets MQTT controller background state to true
  ///
  /// When the app is detached:
  /// - Logs the state change for debugging
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (IsmChatUtility.chatPageControllerRegistered) {
      final controller = IsmChatUtility.chatPageController;
      if (AppLifecycleState.resumed == state &&
          !(controller.conversation?.conversationId.isNullOrEmpty == true)) {
        // mqttController.isAppInBackground = false;

        // Fetch new messages that arrived while app was in background
        // This ensures messages are displayed on receiver's screen
        unawaited(controller.getMessagesFromAPI().then((_) async {
          // After fetching messages, ensure they're loaded from DB
          final conversationId = controller.conversation?.conversationId ?? '';
          if (conversationId.isNotEmpty) {
            await controller.getMessagesFromDB(conversationId);
            // Get status updates first to ensure proper read/delivered state
            await controller.getMessageForStatus();
            // Then mark messages as read - this will trigger proper blue tick updates
            await controller.readAllMessages();
            // Refresh messages one more time to ensure UI updates with latest status
            await controller.getMessagesFromDB(conversationId);
          }
        }));
        IsmChatLog.info('app chat in resumed');
      }
    }

    if (AppLifecycleState.paused == state &&
        IsmChatUtility.chatPageControllerRegistered) {
      unawaited(IsmChatUtility.chatPageController.flushComposerDraft());
    }
    if (AppLifecycleState.paused == state &&
        Get.isRegistered<IsmChatThreadController>()) {
      unawaited(Get.find<IsmChatThreadController>().flushComposerDraft());
    }
    if (AppLifecycleState.paused == state) {
      // Don't set isAppInBackground to avoid disconnection
      // mqttController.isAppInBackground = true;
      IsmChatLog.info('app chat in background');
    }
    if (AppLifecycleState.detached == state) {
      IsmChatLog.info('app chat in killed');
    }
  }

  /// Handles navigation back action with proper cleanup.
  ///
  /// If messages are currently selected, deselects them and prevents navigation.
  /// Otherwise, performs cleanup operations:
  /// - Closes any open overlays
  /// - Updates the last message
  /// - Calls the onBackTap callback if provided
  /// - Navigates back
  ///
  /// Returns `true` if navigation should proceed, `false` otherwise.
  Future<bool> navigateBack() async {
    if (IsmChatUtility.chatPageControllerRegistered) {
      final controller = IsmChatUtility.chatPageController;
      if (controller.isMessageSeleted) {
        // Deselect messages and prevent navigation
        controller.isMessageSeleted = false;
        controller.selectedMessage.clear();
        return false;
      } else {
        // Perform cleanup and navigate back
        IsmChatRoute.goBack();
        controller.closeOverlay();
        final updateMessage = await controller.updateLastMessage();
        IsmChatProperties.chatPageProperties.header?.onBackTap
            ?.call(updateMessage);
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when this route becomes current again after a stacked push/pop.
    final route = ModalRoute.of(context);
    final isShownAsTopPage = IsmChatPageView.isShownAsTopPage(
      isCurrentRoute: route?.isCurrent ?? true,
      secondaryAnimationStatus: route?.secondaryAnimation?.status,
    );
    _handleRouteVisibility(isShownAsTopPage);
    final attachMessagesScrollController =
        IsmChatPageView.shouldAttachMessagesScrollController(
      isShownAsTopPage: isShownAsTopPage,
      hasChatPageAbove: _hasChatPageAbove,
    );

    return CustomWillPopScope(
      onWillPop: () async {
        if (!GetPlatform.isAndroid) return false;
        // Back closes an open emoji / attachment panel first (WhatsApp).
        if (IsmChatUtility.chatPageControllerRegistered &&
            IsmChatUtility.chatPageController.isComposerPanelOpen) {
          IsmChatUtility.chatPageController.closeComposerPanels();
          return false;
        }
        return IsmChat.i.chatPageTag == null ? await navigateBack() : false;
      },
      child: GetPlatform.isIOS
          ? _SwipeGestureDetector(
              onSwipeRight: IsmChat.i.chatPageTag == null ? navigateBack : null,
              child: _IsmChatPageView(
                attachMessagesScrollController: attachMessagesScrollController,
              ),
            )
          : _IsmChatPageView(
              attachMessagesScrollController: attachMessagesScrollController,
            ),
    );
  }
}

/// Internal widget that builds the actual chat page UI.
///
/// This widget handles:
/// - Background decoration (color and image)
/// - App bar (message selection mode or normal header)
/// - Message list display
/// - Message input field
/// - Emoji board
/// - Scroll-to-bottom button
class _IsmChatPageView extends StatelessWidget {
  const _IsmChatPageView({required this.attachMessagesScrollController});

  /// Only the top-most chat page should own the shared
  /// [IsmChatPageController.messagesScrollController]. A chat page with
  /// another chat page above it passes `false`; popups and non-chat pages
  /// keep `true` so the reverse list does not recreate its [ScrollPosition].
  final bool attachMessagesScrollController;

  Widget _defaultComposer() => Container(
        padding: IsmChatConfig
            .chatTheme.chatPageTheme?.textFiledTheme?.textfieldInsets,
        decoration:
            IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme?.decoration,
        // IsmChatComposerPanelLayout drops the bottom inset while a panel shows.
        child: const SafeArea(child: IsmChatMessageField()),
      );

  /// Resolves host input area: [chatInputAreaBuilder] >
  /// deprecated [messageFieldBuilder] > SDK default composer.
  Widget _buildChatInputArea(
    BuildContext context,
    IsmChatPageController controller,
  ) {
    final defaultComposer = _defaultComposer();
    final areaBuilder =
        IsmChatProperties.chatPageProperties.chatInputAreaBuilder;
    if (areaBuilder != null) {
      return areaBuilder(
        context,
        controller.conversation,
        defaultComposer,
      );
    }
    // ignore: deprecated_member_use_from_same_package
    final legacyField =
        IsmChatProperties.chatPageProperties.messageFieldBuilder?.call(
      context,
      controller.conversation,
    );
    return legacyField ?? defaultComposer;
  }

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) {
          final hasConversationWallpaper =
              IsmChatWallpaper.hasWallpaper(controller);
          final showsWebOverlay = IsmChatResponsive.isWeb(context) &&
              (controller.webMedia.isNotEmpty || controller.isCameraView);

          return DecoratedBox(
            decoration: IsmChatWallpaper.decoration(controller),
            child: Scaffold(
              drawerEnableOpenDragGesture: false,
              backgroundColor: hasConversationWallpaper
                  ? Colors.transparent
                  : IsmChatConfig.chatTheme.chatPageTheme?.backgroundColor ??
                      Colors.transparent,
              // The chat makes room for the keyboard itself
              // (IsmChatComposerPanelLayout): panels sit behind it.
              resizeToAvoidBottomInset: showsWebOverlay,
              // App bar: Shows selection mode or normal header
              appBar: controller.isMessageSeleted
                  ? AppBar(
                      systemOverlayStyle: IsmChatConfig.chatTheme
                              .chatPageHeaderTheme?.systemUiOverlayStyle ??
                          SystemUiOverlayStyle(
                            statusBarBrightness: Brightness.dark,
                            statusBarIconBrightness: Brightness.light,
                            statusBarColor:
                                IsmChatConfig.chatTheme.primaryColor ??
                                    IsmChatColors.primaryColorLight,
                          ),
                      leading: IsmChatTapHandler(
                        onTap: () async {
                          controller.isMessageSeleted = false;
                          controller.selectedMessage.clear();
                        },
                        child: Icon(
                          IsmChatResponsive.isWeb(context)
                              ? Icons.close_rounded
                              : Icons.arrow_back_rounded,
                        ),
                      ),
                      titleSpacing: IsmChatDimens.four,
                      title: Text(
                        '${controller.selectedMessage.length} Messages',
                        style: IsmChatConfig
                                .chatTheme.chatPageHeaderTheme?.titleStyle ??
                            IsmChatStyles.w600White18,
                      ),
                      backgroundColor: IsmChatConfig
                              .chatTheme.chatPageHeaderTheme?.backgroundColor ??
                          IsmChatConfig.chatTheme.primaryColor,
                      iconTheme: IconThemeData(
                          color: IsmChatConfig
                                  .chatTheme.chatPageHeaderTheme?.iconColor ??
                              IsmChatColors.whiteColor),
                      actions: [
                        // Delete button for selected messages
                        IconButton(
                          onPressed: () async {
                            // Convert selected messages to map format
                            var selectedMessage =
                                <String, IsmChatMessageModel>{};
                            for (var i = 0;
                                i < controller.selectedMessage.length;
                                i++) {
                              final message = controller.selectedMessage[i];
                              final messageId = message.messageId ?? '';
                              final stableKey = messageId.isNotEmpty
                                  ? messageId
                                  : message.key;
                              // Add index suffix to prevent key collisions for media
                              // groups where multiple messages can share same timestamp key.
                              selectedMessage['${stableKey}_$i'] = message;
                            }
                            final allSelectedFromMe =
                                controller.isAllMessagesFromMe();
                            controller.showDialogForDeleteMultipleMessage(
                              allSelectedFromMe,
                              selectedMessage,
                            );
                          },
                          icon: Icon(
                            Icons.delete_rounded,
                            color: IsmChatConfig
                                    .chatTheme.chatPageHeaderTheme?.iconColor ??
                                IsmChatColors.whiteColor,
                          ),
                        ),
                      ],
                    )
                  : IsmChatPageHeader(
                      // Handle profile tap: Use custom callback, or navigate to conversation info
                      onTap: IsmChatProperties
                                  .chatPageProperties.header?.onProfileTap !=
                              null
                          ? () => IsmChatProperties
                              .chatPageProperties.header?.onProfileTap
                              ?.call(controller.conversation)
                          : IsmChatProperties.chatPageProperties.header
                                      ?.profileImageBuilder !=
                                  null
                              ? null
                              : controller.isActionAllowed == false
                                  ? () {
                                      // Navigate to conversation info if allowed
                                      if (controller.isActionAllowed == false &&
                                          controller.isBroadcast == false) {
                                        // Don't navigate if user was removed from group
                                        if (!(controller
                                                    .conversation
                                                    ?.lastMessageDetails
                                                    ?.customType ==
                                                IsmChatCustomMessageType
                                                    .removeMember &&
                                            controller
                                                    .conversation
                                                    ?.lastMessageDetails
                                                    ?.userId ==
                                                IsmChatConfig
                                                    .communicationConfig
                                                    .userConfig
                                                    .userId)) {
                                          if (IsmChatResponsive.isWeb(
                                              context)) {
                                            IsmChatUtility
                                                    .conversationController
                                                    .isRenderChatPageaScreen =
                                                IsRenderChatPageScreen
                                                    .coversationInfoView;
                                          } else {
                                            IsmChatRoute.goToRoute(
                                                const IsmChatConverstaionInfoView());
                                          }
                                        }
                                      }
                                    }
                                  : null,
                    ),
              // Body content: Shows media preview, camera view, or main chat interface
              body: IsmChatResponsive.isWeb(context) &&
                      controller.webMedia.isNotEmpty
                  ? const WebMediaPreview()
                  : IsmChatResponsive.isWeb(context) && controller.isCameraView
                      ? const IsmChatCameraView()
                      : _ComposerPanelArea(
                          controller: controller,
                          child: Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            Container(
                              decoration: hasConversationWallpaper
                                  ? null
                                  : IsmChatConfig
                                      .chatTheme.chatPageTheme?.pageDecoration,
                              // sizeOf: MediaQuery.of made the whole page
                              // (list included) rebuild on every keyboard
                              // animation frame (viewInsets change).
                              height: MediaQuery.sizeOf(context).height,
                              width: MediaQuery.sizeOf(context).width,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Messages list area
                                  Expanded(
                                    child: controller.isMessagesLoading
                                        ? const IsmChatLoadingDialog()
                                        : _MessagesTapArea(
                                            controller: controller,
                                            child: AbsorbPointer(
                                              // Prevent interactions when overlay is shown
                                              absorbing: controller.hasOverlay,
                                              child: Stack(
                                                alignment: Alignment.bottomLeft,
                                                children: [
                                                  // Messages list or empty state
                                                  controller.messages.isNotEmpty
                                                      ? Align(
                                                          alignment: Alignment
                                                              .topCenter,
                                                          child: NotificationListener<
                                                              ScrollNotification>(
                                                            onNotification:
                                                                controller
                                                                    .handleMessagesScrollNotification,
                                                            child: ListView
                                                                .builder(
                                                              physics:
                                                                  const AlwaysScrollableScrollPhysics(
                                                                parent:
                                                                    ClampingScrollPhysics(),
                                                              ),
                                                              // Shared controller must only attach to the
                                                              // top-most chat page. Chat pages underneath
                                                              // another chat page keep `null` so
                                                              // scroll/pagination work after popping back.
                                                              controller:
                                                                  attachMessagesScrollController
                                                                      ? controller
                                                                          .messagesScrollController
                                                                      : null,
                                                              scrollDirection:
                                                                  Axis.vertical,
                                                              shrinkWrap: true,
                                                              keyboardDismissBehavior:
                                                                  ScrollViewKeyboardDismissBehavior
                                                                      .onDrag,
                                                              padding: IsmChatDimens
                                                                  .edgeInsets4_8,
                                                              reverse: true,
                                                              addAutomaticKeepAlives:
                                                                  true,
                                                              // Index 0 is the newest message, so every new
                                                              // message shifts all indices. Without this the
                                                              // list re-created every built row on each one.
                                                              findChildIndexCallback:
                                                                  _messageIndexLookup(
                                                                controller
                                                                    .messages,
                                                              ),
                                                              itemCount:
                                                                  controller
                                                                      .messages
                                                                      .length,
                                                              itemBuilder:
                                                                  (_, index) {
                                                                if (!controller
                                                                    .controllerIsRegister) {
                                                                  return IsmChatDimens
                                                                      .box0;
                                                                }
                                                                final messages =
                                                                    controller
                                                                        .messages;
                                                                final message =
                                                                    messages[messages
                                                                            .length -
                                                                        1 -
                                                                        index];
                                                                return IsmChatMessage(
                                                                  index,
                                                                  message,
                                                                  key: ValueKey(
                                                                    message
                                                                        .listWidgetKey,
                                                                  ),
                                                                );
                                                              },
                                                            ),
                                                          ),
                                                        )
                                                      : IsmChatProperties
                                                              .chatPageProperties
                                                              .placeholder ??
                                                          IsmChatEmptyView(
                                                            icon: const Icon(
                                                              Icons
                                                                  .chat_outlined,
                                                            ),
                                                            text: IsmChatStrings
                                                                .noMessages,
                                                          ),
                                                  // Mention user list overlay
                                                  Obx(() => Align(
                                                        alignment:
                                                            IsmChatResponsive
                                                                    .isWeb(
                                                                        context)
                                                                ? Alignment
                                                                    .bottomCenter
                                                                : Alignment
                                                                    .bottomLeft,
                                                        child: controller
                                                                .showMentionUserList
                                                            ? const MentionUserList()
                                                            : const SizedBox
                                                                .shrink(),
                                                      )),
                                                ],
                                              ),
                                            ),
                                          ),
                                  ),
                                  // Message input restrictions and input field
                                  if (controller.conversation?.isGroup == true &&
                                      (controller.isActionAllowed == true ||
                                          controller.conversation
                                                  ?.hasCurrentUserLeftGroup ==
                                              true ||
                                          controller.conversation
                                                  ?.isLastMessageCurrentUserRemovedFromGroup ==
                                              true)) ...[
                                    _MessageNotAllowedWidget(
                                      showMessage: controller.conversation
                                                  ?.isCurrentUserRemovedFromGroup ==
                                              true
                                          ? IsmChatStrings.removeGroupMessage
                                          : IsmChatStrings.leftGroupMessage,
                                    )
                                  ] else if (IsmChatProperties
                                              .chatPageProperties
                                              .messageAllowedConfig
                                              ?.isShowTextfiledConfig !=
                                          null &&
                                      !(IsmChatProperties
                                              .chatPageProperties
                                              .messageAllowedConfig
                                              ?.isShowTextfiledConfig
                                              ?.isShowMessageAllowed
                                              .call(context,
                                                  controller.conversation) ==
                                          true)) ...[
                                    // Custom message restriction from properties
                                    _MessageNotAllowedWidget(
                                      showMessage: IsmChatProperties
                                              .chatPageProperties
                                              .messageAllowedConfig
                                              ?.isShowTextfiledConfig
                                              ?.shwoMessage
                                              ?.call(context,
                                                  controller.conversation) ??
                                          '',
                                      messageWidget: IsmChatProperties
                                          .chatPageProperties
                                          .messageAllowedConfig
                                          ?.isShowTextfiledConfig
                                          ?.messageWidget
                                          ?.call(
                                              context, controller.conversation),
                                    )
                                  ] else if (controller.conversation
                                          ?.isOpponentDetailsEmpty ==
                                      true) ...[
                                    // Opponent user has been deleted
                                    _MessageNotAllowedWidget(
                                      showMessage:
                                          IsmChatStrings.userDeleteMessage,
                                    )
                                  ] else ...[
                                    _buildChatInputArea(
                                      context,
                                      controller,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            // Scroll to bottom button (shown when there are unread messages)
                            Obx(
                              () => !controller.showDownSideButton
                                  ? IsmChatDimens.box0
                                  : Positioned(
                                      // Sit above the compose bar + send button (right-aligned).
                                      bottom: IsmChatResponsive.isMobile(
                                              context)
                                          ? controller.isreplying
                                              ? IsmChatDimens.oneHundredSeventy
                                              : IsmChatDimens.oneHundredTwenty
                                          : IsmChatDimens.oneHundredSeventy,
                                      right: IsmChatDimens.eight,
                                      child: IsmChatTapHandler(
                                        onTap: controller.scrollDown,
                                        child: Container(
                                          margin: IsmChatDimens.edgeInsets4,
                                          decoration: BoxDecoration(
                                            color: IsmChatConfig
                                                .chatTheme.backgroundColor
                                                ?.applyIsmOpacity(0.5),
                                            border: Border.all(
                                              color: IsmChatConfig
                                                      .chatTheme.primaryColor ??
                                                  IsmChatColors
                                                      .primaryColorLight,
                                              width: 1.5,
                                            ),
                                            shape: BoxShape.circle,
                                          ),
                                          padding: IsmChatDimens.edgeInsets8,
                                          child: Icon(
                                            Icons.expand_more_rounded,
                                            color: IsmChatConfig
                                                .chatTheme.primaryColor,
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                          ),
                        ),
            ).withUnfocusGestureDetctor(context),
          );
        },
      );
}

/// Messages and composer ([child]) above the shared keyboard / emoji /
/// attachment area.
///
/// Reads the panel flags in its own [Obx], so a panel swap does not rebuild
/// [child] (every visible message) on the frame the swap starts.
class _ComposerPanelArea extends StatelessWidget {
  const _ComposerPanelArea({required this.controller, required this.child});

  final IsmChatPageController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => Obx(
        () => IsmChatComposerPanelLayout(
          showEmoji: controller.showEmojiBoard,
          showAttachments: controller.showAttachmentBoard,
          focusNode: controller.messageFocusNode,
          emojiBoard: const EmojiBoard(),
          attachmentBoard: IsmChatAttachmentBoard(
            onSelected: controller.onAttachmentBoardItemTapped,
          ),
          child: child,
        ),
      );
}

/// Closes the message overlay when tapping on the messages area; otherwise a
/// tap closes the attachment panel. Own [Obx] for the same reason as
/// [_ComposerPanelArea].
class _MessagesTapArea extends StatelessWidget {
  const _MessagesTapArea({required this.controller, required this.child});

  final IsmChatPageController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => Obx(
        () {
          // Read the Rx first so Obx always subscribes.
          final isPanelOpen = controller.showAttachmentBoard;
          return GestureDetector(
            onTap: controller.hasOverlay
                ? controller.closeOverlay
                : isPanelOpen
                    ? () => controller.toggleAttachmentBoard(false, false)
                    : null,
            child: child,
          );
        },
      );
}

/// Widget that displays a message when message input is not allowed.
///
/// This widget is shown in various scenarios:
/// - User was removed from a group
/// - Opponent user has been deleted
/// - Custom message restrictions are configured
///
/// The [showMessage] parameter contains the text to display.
/// The [messageWidget] parameter is optional and allows customizing the message widget.
class _MessageNotAllowedWidget extends StatelessWidget {
  const _MessageNotAllowedWidget({
    required this.showMessage,
    this.messageWidget,
  });

  /// The message text to display when message input is not allowed.
  final String showMessage;

  /// Optional custom widget to display instead of the default text message.
  final Widget? messageWidget;

  @override
  Widget build(BuildContext context) => Container(
        color: IsmChatConfig.chatTheme.backgroundColor,
        width: double.maxFinite,
        child: SafeArea(
          child: Center(
            child: SizedBox(
              width: IsmChatDimens.percentWidth(.9),
              child: messageWidget ??
                  Text(
                    showMessage,
                    style: IsmChatResponsive.isWeb(context)
                        ? IsmChatStyles.w600Black20
                        : IsmChatStyles.w600Black12,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                  ),
            ),
          ),
        ),
      );
}

/// Custom gesture detector that requires a deliberate swipe gesture to trigger navigation.
///
/// This widget prevents accidental navigation by requiring both:
/// - A minimum drag distance (100 pixels)
/// - A minimum velocity (300 pixels per second)
///
/// This ensures only intentional swipe gestures trigger the back navigation.
class _SwipeGestureDetector extends StatefulWidget {
  const _SwipeGestureDetector({
    required this.child,
    this.onSwipeRight,
  });

  final Widget child;
  final VoidCallback? onSwipeRight;

  @override
  State<_SwipeGestureDetector> createState() => _SwipeGestureDetectorState();
}

class _SwipeGestureDetectorState extends State<_SwipeGestureDetector> {
  double _dragDistance = 0.0;
  static const double _minDragDistance = 100.0;
  static const double _minVelocity = 300.0;

  @override
  Widget build(BuildContext context) {
    if (widget.onSwipeRight == null) {
      return widget.child;
    }

    return GestureDetector(
      onHorizontalDragStart: (_) {
        _dragDistance = 0.0;
      },
      onHorizontalDragUpdate: (details) {
        // Only track rightward swipes (positive dx)
        if (details.delta.dx > 0) {
          _dragDistance += details.delta.dx;
        }
      },
      onHorizontalDragEnd: (details) {
        final velocity = details.velocity.pixelsPerSecond.dx;
        // Require both minimum distance and velocity for a deliberate swipe
        if (_dragDistance >= _minDragDistance && velocity >= _minVelocity) {
          widget.onSwipeRight?.call();
        }
        _dragDistance = 0.0;
      },
      child: widget.child,
    );
  }
}

/// `findChildIndexCallback` for the reversed message list: maps a row's
/// `ValueKey(listWidgetKey)` to its current index (newest message = 0), so
/// existing rows keep their element and state when a new message arrives.
ChildIndexGetter _messageIndexLookup(List<IsmChatMessageModel> messages) {
  final last = messages.length - 1;
  final indexByKey = <String, int>{
    for (var i = 0; i < messages.length; i++) messages[i].listWidgetKey: last - i,
  };
  return (key) => key is ValueKey<String> ? indexByKey[key.value] : null;
}
