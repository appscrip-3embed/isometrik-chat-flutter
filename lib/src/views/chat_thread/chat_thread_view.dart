import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/inline_gallery_controller.dart'
    show IsmChatInlineGallery;
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/message_not_allowed_banner.dart';

/// The Slack-style thread panel: one root message and all of its replies.
///
/// Opened by tapping the "N replies" footer ([IsmChatThreadFooter]) or the
/// "Reply in thread" focus-menu action, and by host apps via
/// `IsmChat.i.openThread(message)`. Mobile pushes it as a route; web shows it
/// in a dialog (see `IsmChatDelegate.openThread`).
///
/// Everything on screen comes from [IsmChatThreadController]:
/// - the root card (sticky at the top),
/// - the replies, oldest-first, paging older ones in on scroll,
/// - the composer with "Also send to channel".
///
/// Customize copy / rows with [IsmChatProperties.threadProperties] and styling
/// with [IsmChatThemeData.threadTheme]. Requires
/// [IsmChatConfig.threadsEnabled]; with threads off this view is never shown.
///
/// Long-press on root or reply rows does not offer **Reply**, **Reply in thread**,
/// or **View thread** ([IsmChatThreadCoordinator.shouldShowReplyFocusMenu],
/// [IsmChatThreadCoordinator.shouldShowReplyInThreadFocusMenu]).
class IsmChatThreadView extends StatefulWidget {
  const IsmChatThreadView({
    required this.rootMessage,
    this.conversation,
    this.autofocusComposer = true,
    super.key,
  });

  /// The channel message whose thread is being opened.
  final IsmChatMessageModel rootMessage;

  /// Conversation the thread belongs to. Falls back to the live chat page's
  /// conversation when omitted.
  final IsmChatConversationModel? conversation;

  /// Whether to put the cursor (and keyboard) in the reply field on open.
  /// `true` for "Reply in thread"; `false` when opened to read the replies
  /// (the "N replies" footer, "replied to a thread" context).
  final bool autofocusComposer;

  @override
  State<IsmChatThreadView> createState() => _IsmChatThreadViewState();
}

class _IsmChatThreadViewState extends State<IsmChatThreadView> {
  final _scrollController = ScrollController();
  late final IsmChatThreadController _controller;

  IsmChatThreadProperties get _props => IsmChatProperties.threadProperties;

  /// Expected thread id for [widget.rootMessage] (resolves also-sent rows).
  String get _targetThreadId =>
      IsmChatThreadCoordinator.threadIdOf(widget.rootMessage);

  /// Panel state matches [widget.rootMessage] (avoids stale reply lists).
  bool get _isPanelSynced => _controller.threadRootId == _targetThreadId;

  @override
  void initState() {
    super.initState();
    IsmChatThreadBinding().dependencies();
    _controller = Get.find<IsmChatThreadController>();
    _scrollController.addListener(_onScroll);
    _controller.onScrollRepliesToBottom = _scrollRepliesToBottom;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Focus on the first frame: do not wait for the replies to load.
      if (widget.autofocusComposer) _focusComposer();
      unawaited(_syncPanelIfNeeded());
    });
  }

  /// Slack: "Reply in thread" puts the cursor in the reply field.
  /// Skipped when [IsmChatThreadView.autofocusComposer] is off (opened from
  /// the "N replies" footer to read), when the composer is not shown (e.g. the
  /// "left group" banner), or when an emoji / attachment panel already owns
  /// the keyboard area.
  void _focusComposer() {
    if (!mounted) return;
    final focusNode = _controller.replyFocusNode;
    if (focusNode.context == null || focusNode.hasFocus) return;
    if (_controller.isComposerPanelOpen) return;
    focusNode.requestFocus();
  }

  @override
  void didUpdateWidget(covariant IsmChatThreadView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rootMessage.messageId != widget.rootMessage.messageId ||
        IsmChatThreadCoordinator.threadIdOf(oldWidget.rootMessage) !=
            _targetThreadId) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncPanelIfNeeded());
    }
  }

  /// Opens or re-targets the panel when the delegate has not already done so.
  Future<void> _syncPanelIfNeeded() async {
    if (!IsmChatThreadCoordinator.canOpenThread(widget.rootMessage)) return;
    if (!_isPanelSynced) {
      await _controller.openThread(
        root: widget.rootMessage,
        conversation: widget.conversation,
      );
    }
    _props.onThreadOpened?.call(widget.rootMessage);
  }

  @override
  void dispose() {
    _controller.onScrollRepliesToBottom = null;
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _controller.closeThread();
    super.dispose();
  }

  /// After the user sends text or an attachment, reveal the newest reply.
  void _scrollRepliesToBottom() {
    unawaited(_animateRepliesScrollToEnd());
  }

  Future<void> _animateRepliesScrollToEnd() async {
    if (!mounted || !_scrollController.hasClients) return;
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted || !_scrollController.hasClients) return;
    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: IsmChatConfig.animationDuration,
      curve: Curves.fastOutSlowIn,
    );
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 160) {
      _controller.loadMoreReplies();
    }
  }

  /// Dismisses the composer keyboard when scrolling replies or tapping the
  /// thread content (same pattern as [IsmChatSearchMessgae]).
  Widget _wrapKeyboardDismissBehavior(Widget child) =>
      NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification) {
            IsmChatUtility.hideKeyboard();
            // A user drag also closes the attachment panel (not autoscroll).
            if (notification.dragDetails != null &&
                _controller.showAttachmentBoard) {
              _controller.closeAttachmentBoard();
            }
          }
          return false;
        },
        child: GestureDetector(
          onTap: () {
            IsmChatUtility.hideKeyboard();
            if (_controller.showAttachmentBoard) {
              _controller.closeAttachmentBoard();
            }
          },
          behavior: HitTestBehavior.translucent,
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = IsmChatThemeResolver.threadFromConfig(context);
    // Match [IsmChatConversations] unless the host set [IsmChatThemeData.threadTheme].
    final scaffoldBackground = IsmChatConfig.chatTheme.threadTheme != null
        ? theme.scaffoldBackgroundColor
        : IsmChatConfig.chatTheme.chatListTheme?.backGroundColor ??
            theme.scaffoldBackgroundColor;
    final page = Scaffold(
      // IsmChatComposerPanelLayout makes room for the keyboard itself.
      resizeToAvoidBottomInset: false,
      backgroundColor: scaffoldBackground,
      appBar: IsmChatAppBar(
        title: Text(
          _props.title ?? IsmChatStrings.threadTitle,
          style: IsmChatConfig.chatTheme.chatPageHeaderTheme?.titleStyle ??
              IsmChatStyles.w600White18,
        ),
        onBack: () => IsmChatRoute.goBack<void>(),
      ),
      body: _withComposerPanels(
        Obx(
          () => Column(
            children: [
              Expanded(
                // Single scrollable: root + replies. A nested [Column] with a
                // fixed root tile overflowed when the keyboard shrank the body.
                child: _wrapKeyboardDismissBehavior(
                  CustomScrollView(
                    controller: _scrollController,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverToBoxAdapter(
                        child: IsmChatThreadMessageTile(
                          message: _controller.root ?? widget.rootMessage,
                          isRoot: true,
                        ),
                      ),
                      SliverToBoxAdapter(child: _replyCountRow(theme)),
                      ..._replySlivers(theme),
                    ],
                  ),
                ),
              ),
              _threadComposerShell(context),
            ],
          ),
        ),
      ),
    ).withUnfocusGestureDetctor(context);
    // Android back closes an open emoji / attachment panel first (same as
    // the chat page). iOS keeps its swipe-back.
    return Obx(() {
      // Read the Rx first so Obx always subscribes, whatever the platform.
      final panelOpen = _controller.isComposerPanelOpen;
      return PopScope(
        canPop: !(panelOpen && GetPlatform.isAndroid),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          // An expanded inline gallery collapses to the panel first.
          if (IsmChatInlineGallery.handleBack()) return;
          _controller.closeComposerPanels();
        },
        child: page,
      );
    });
  }

  /// Same rule as the chat page: when the user has left or was removed from
  /// the group, show the "left / removed" banner instead of the composer.
  ///
  /// Prefers the live chat page state for this conversation (updated on leave
  /// and by the details API); falls back to the conversation the thread
  /// opened with.
  Widget _threadComposerShell(BuildContext context) => Obx(() {
        final conversationId = _controller.conversationId;
        final chatPage = IsmChatUtility.chatPageControllerRegistered &&
                conversationId.isNotEmpty &&
                IsmChatUtility.chatPageController.conversation
                        ?.conversationId ==
                    conversationId
            ? IsmChatUtility.chatPageController
            : null;
        final conversation = chatPage?.conversation ?? _controller.conversation;
        if (IsmChatMessageNotAllowedBanner.isOutOfGroup(
          conversation,
          isActionAllowed: chatPage?.isActionAllowed ?? false,
        )) {
          return IsmChatMessageNotAllowedBanner(
            key: const Key('ism-thread-not-allowed'),
            showMessage:
                IsmChatMessageNotAllowedBanner.outOfGroupMessage(conversation),
          );
        }
        return _threadComposer(context);
      });

  /// Outer composer chrome matches [_IsmChatPageView._defaultComposer].
  /// Field background, border, emoji, and attach icons use the same
  /// [IsmChatPageTheme.textFiledTheme] as [IsmChatMessageField].
  Widget _threadComposer(BuildContext context) => Container(
        padding: IsmChatConfig
            .chatTheme.chatPageTheme?.textFiledTheme?.textfieldInsets,
        decoration:
            IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme?.decoration,
        // IsmChatComposerPanelLayout drops the bottom inset while a panel shows.
        child: SafeArea(
          child: IsmChatThreadComposer(controller: _controller),
        ),
      );

  /// Same layout as the chat page: replies and composer ([child]) above
  /// the shared keyboard / emoji / attachment area. The boards and [child]
  /// are built outside the panel [Obx], so a panel swap does not rebuild them.
  Widget _withComposerPanels(Widget child) {
    final emojiBoard = Obx(
      () => IsmChatComposerEmojiBoard(
        key: const Key('ism-thread-emoji-board'),
        textController: _controller.replyController,
        emojiBoardTab: _controller.emojiBoardTab,
        onTabChanged: (tab) => _controller.emojiBoardTab = tab,
        onBeforeGiphySend: () async {
          _controller.syncSendTarget();
        },
        onAfterGiphySend: _controller.closeEmojiBoard,
      ),
    );
    final attachmentBoard = IsmChatAttachmentBoard(
      key: const Key('ism-thread-attachment-board'),
      onSelected: _controller.onAttachmentBoardItemTapped,
      onAssetsPicked: _controller.onInlineGalleryAssetsPicked,
      onClose: _controller.closeComposerPanels,
    );
    return Obx(
      () => IsmChatComposerPanelLayout(
        showEmoji: _controller.showEmojiBoard,
        showAttachments: _controller.showAttachmentBoard,
        focusNode: _controller.replyFocusNode,
        emojiBoard: emojiBoard,
        attachmentBoard: attachmentBoard,
        child: child,
      ),
    );
  }

  Widget _replyCountRow(IsmChatThreadTheme theme) {
    final count = _controller.replyCount;
    if (count <= 0) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: IsmChatDimens.twelve,
        vertical: IsmChatDimens.four,
      ),
      child: Row(
        children: [
          Text(
            IsmChatStrings.threadReplyCountLabel(count),
            key: const Key('ism-thread-reply-count'),
            style: theme.replyCountSummaryStyle,
          ),
          IsmChatDimens.boxWidth8,
          Expanded(child: Divider(color: theme.dividerColor)),
        ],
      ),
    );
  }

  /// Reply list as slivers for [CustomScrollView] (keyboard-safe layout).
  List<Widget> _replySlivers(IsmChatThreadTheme theme) {
    if (!_isPanelSynced && _controller.replies.isNotEmpty) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: IsmChatLoadingDialog()),
        ),
      ];
    }
    if (_controller.isLoading && _controller.replies.isEmpty) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: IsmChatLoadingDialog()),
        ),
      ];
    }
    if (_controller.replies.isEmpty) {
      if (_controller.loadErrorMessage.isNotEmpty) {
        return [
          SliverFillRemaining(
            hasScrollBody: false,
            child: _retry(theme),
          ),
        ];
      }
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _props.emptyPlaceholder ??
              Center(
                child: Padding(
                  padding: EdgeInsets.all(IsmChatDimens.twenty),
                  child: Text(
                    IsmChatStrings.threadNoReplies,
                    key: const Key('ism-thread-empty'),
                    textAlign: TextAlign.center,
                    style: theme.emptyTextStyle,
                  ),
                ),
              ),
        ),
      ];
    }

    final replyCount = _controller.replies.length;
    final hasPaginator = _controller.isPaginating;
    final childCount = replyCount * 2 - 1 + (hasPaginator ? 1 : 0);

    return [
      SliverPadding(
        key: const Key('ism-thread-replies'),
        padding: EdgeInsets.only(bottom: IsmChatDimens.eight),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, index) {
              if (hasPaginator && index == childCount - 1) {
                return Padding(
                  padding: EdgeInsets.all(IsmChatDimens.twelve),
                  child: Center(
                    child: SizedBox(
                      height: IsmChatDimens.twenty,
                      width: IsmChatDimens.twenty,
                      child: const CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                );
              }
              if (index.isOdd) {
                return Divider(
                  height: IsmChatDimens.one,
                  color: theme.dividerColor,
                );
              }
              final reply = _controller.replies[index ~/ 2];
              // No row-level tap: media rows handle their own taps (preview /
              // open file); text rows only react to @mention / link taps.
              return IsmChatThreadMessageTile(message: reply);
            },
            childCount: childCount,
          ),
        ),
      ),
    ];
  }

  Widget _retry(IsmChatThreadTheme theme) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _controller.loadErrorMessage,
              textAlign: TextAlign.center,
              style: theme.errorTextStyle,
            ),
            IsmChatDimens.boxHeight8,
            TextButton(
              key: const Key('ism-thread-retry'),
              onPressed: _controller.loadReplies,
              child: Text(IsmChatStrings.threadRetry),
            ),
          ],
        ),
      );
}
