part of '../chat_page_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// Message operations mixin for IsmChatPageController.
///
/// This mixin handles message selection, overlay display, reply functionality,
/// media preview, and message information operations.
mixin IsmChatPageMessageOperationsMixin on GetxController {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  /// Handles reply tap on a message.
  void onReplyTap(IsmChatMessageModel message) {
    // Left / removed from the group: no composer, so no reply.
    if (message.isInReadOnlyGroupChat) return;
    _controller.cancelEditMessage();
    _controller.isreplying = true;
    _controller.replayMessage = message;
    _controller.focusComposer();
  }

  /// Handles menu item selection for a message.
  Future<void> onMenuItemSelected(
    IsmChatFocusMenuType menuType,
    IsmChatMessageModel message,
    BuildContext context,
  ) async {
    switch (menuType) {
      case IsmChatFocusMenuType.info:
        await _controller.getMessageInformation(message);

        break;
      case IsmChatFocusMenuType.reply:
        if (IsmChatThreadCoordinator.isMessageInOpenThreadPanel(message) &&
            Get.isRegistered<IsmChatThreadController>()) {
          Get.find<IsmChatThreadController>().beginReplyTo(message);
          break;
        }
        _controller.onReplyTap(message);
        break;
      case IsmChatFocusMenuType.replyInThread:
        // Slack-style: open the thread panel instead of quoting inline. Only
        // offered while IsmChatConfig.threadsEnabled is true (see
        // IsmChatMessageModel.focusMenuList).
        final panelRoot = IsmChatThreadCoordinator.resolveThreadPanelRoot(
          message,
          _controller.messages,
        );
        await IsmChat.i.openThread(
          panelRoot,
          conversation: _controller.conversation,
        );
        break;
      case IsmChatFocusMenuType.forward:
        if (_startsSelection(message)) {
          _enterSelection(message, IsmChatMessageSelectionAction.forward);
          break;
        }
        await _openForward(
          context,
          _getGroupedMediaMessagesForSelection(message),
        );
        break;
      case IsmChatFocusMenuType.copy:
        await Clipboard.setData(ClipboardData(text: message.body));
        IsmChatUtility.showToast('Message copied');
        break;
      case IsmChatFocusMenuType.delete:
        if (_startsSelection(message)) {
          _enterSelection(message, IsmChatMessageSelectionAction.delete);
          break;
        }
        await _controller.showDialogForMessageDelete(message);
        break;
      case IsmChatFocusMenuType.edit:
        if (IsmChatThreadCoordinator.isMessageInOpenThreadPanel(message) &&
            Get.isRegistered<IsmChatThreadController>()) {
          Get.find<IsmChatThreadController>().beginEditMessage(message);
          break;
        }
        _controller.beginEditMessage(message);
        break;
      case IsmChatFocusMenuType.save:
        await _controller.saveMedia(message);
        break;
      case IsmChatFocusMenuType.markUnread:
        await IsmChatMarkUnreadCoordinator.markUnread(
          conversationId: _controller.conversation?.conversationId ?? '',
          messageId: message.messageId ?? '',
        );
        break;
      // Never in the menu any more; kept for host code that still calls it.
      // ignore: deprecated_member_use_from_same_package
      case IsmChatFocusMenuType.selectMessage:
        _enterSelection(message, IsmChatMessageSelectionAction.delete);
        break;
    }
  }

  /// Forward / Delete start multi-select (WhatsApp) unless the host turned
  /// [IsmChatFeature.selectMessage] off, or [message] is in the thread panel:
  /// selection and its bar live on the channel page only.
  bool _startsSelection(IsmChatMessageModel message) =>
      IsmChatProperties.chatPageProperties.features
          .contains(IsmChatFeature.selectMessage) &&
      !IsmChatThreadCoordinator.isMessageInOpenThreadPanel(message);

  /// Starts selection mode with [message] (and its media grid) selected; the
  /// bottom bar offers [action].
  void _enterSelection(
    IsmChatMessageModel message,
    IsmChatMessageSelectionAction action,
  ) {
    // The action bar replaces the composer: drop keyboard, panels, search.
    if (_controller.isInMessageSearch) _controller.closeMessageSearch();
    _controller.closeComposerPanels();
    _controller.messageFocusNode.unfocus();
    _controller.selectedMessage.clear();
    _controller.messageSelectionAction = action;
    _controller.isMessageSeleted = true;
    for (final groupedMessage in _getGroupedMediaMessagesForSelection(message)) {
      _addSelectedMessageIfMissing(groupedMessage);
    }
  }

  /// Leaves selection mode and drops the selection.
  void exitMessageSelection() {
    _controller.selectedMessage.clear();
    _controller.isMessageSeleted = false;
  }

  /// Whether every selected message can be forwarded.
  bool get canForwardSelection =>
      _controller.selectedMessage.isNotEmpty &&
      _controller.selectedMessage.every(
        (e) => e.customType != IsmChatCustomMessageType.deletedForEveryone,
      );

  /// Selection bar "Forward": forwards the selected messages oldest first.
  /// Leaves selection mode once sent; backing out of the picker keeps it.
  Future<void> forwardSelectedMessages(BuildContext context) async {
    if (!canForwardSelection) return;
    final messages = List<IsmChatMessageModel>.from(_controller.selectedMessage)
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
    if (await _openForward(context, messages)) exitMessageSelection();
  }

  /// Selection bar "Delete": asks how to delete the selected messages.
  void deleteSelectedMessages() {
    final selected = _controller.selectedMessage;
    if (selected.isEmpty) return;
    // Index suffix: media-group rows can share the same timestamp key.
    final messages = <String, IsmChatMessageModel>{};
    for (var i = 0; i < selected.length; i++) {
      final message = selected[i];
      final messageId = message.messageId ?? '';
      final stableKey = messageId.isNotEmpty ? messageId : message.key;
      messages['${stableKey}_$i'] = message;
    }
    _controller.showDialogForDeleteMultipleMessage(
      _controller.isAllMessagesFromMe(),
      messages,
    );
  }

  /// Host [IsmChatPageProperties.forwardToUserList], else the SDK forward
  /// picker, for [messages]. Returns whether they were handed off / sent
  /// (a host callback counts as handed off).
  Future<bool> _openForward(
    BuildContext context,
    List<IsmChatMessageModel> messages,
  ) async {
    if (messages.isEmpty) return false;
    _controller.conversationController.forwardedList.clear();
    final hostForward = IsmChatProperties.chatPageProperties.forwardToUserList;
    if (hostForward != null) {
      hostForward(context, messages, _controller.conversation);
      return true;
    }
    final view = IsmChatForwardView(
      message: messages.first,
      messages: messages,
      conversation: _controller.conversation!,
    );
    final sent = IsmChatResponsive.isWeb(
            IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context)
        ? await IsmChatContextWidget.showDialogContext<bool>(
            content: IsmChatPageDailog(child: view),
          )
        : await IsmChatRoute.goToRoute<bool>(view);
    return sent == true;
  }

  /// Handles message selection/deselection.
  void onMessageSelect(IsmChatMessageModel ismChatChatMessageModel) {
    if (_controller.isMessageSeleted) {
      final groupedMessages =
          _getGroupedMediaMessagesForSelection(ismChatChatMessageModel);
      final allGroupedSelected = groupedMessages.every(
        (groupedMessage) => _controller.selectedMessage.any((selectedMessage) =>
            _messageIdentity(selectedMessage) ==
            _messageIdentity(groupedMessage)),
      );

      if (allGroupedSelected) {
        for (final groupedMessage in groupedMessages) {
          _controller.selectedMessage.removeWhere(
            (message) =>
                _messageIdentity(message) == _messageIdentity(groupedMessage),
          );
        }
      } else {
        for (final groupedMessage in groupedMessages) {
          _addSelectedMessageIfMissing(groupedMessage);
        }
      }

      // Like WhatsApp, selection mode stays open at "0 Selected" (actions
      // disabled) until X / back or an action completes.
    }
  }

  void _addSelectedMessageIfMissing(IsmChatMessageModel message) {
    final alreadySelected = _controller.selectedMessage.any(
      (selectedMessage) =>
          _messageIdentity(selectedMessage) == _messageIdentity(message),
    );
    if (!alreadySelected) {
      _controller.selectedMessage.add(message);
    }
  }

  /// Matches the visible media grid via [IsmChatMediaGridGrouping]; GIF/sticker
  /// rows are not batch-selected unless they share a true grid group.
  List<IsmChatMessageModel> _getGroupedMediaMessagesForSelection(
    IsmChatMessageModel message,
  ) {
    final allMessages = _controller.messages
        .where((msg) => msg.customType != IsmChatCustomMessageType.date)
        .toList();
    return IsmChatMediaGridGrouping.collectActionableGroup(allMessages, message);
  }

  /// Whether [message] is in the current multi-select set (stable identity).
  bool isMessageInSelection(IsmChatMessageModel message) {
    final selected = _controller.selectedMessage;
    // Called for every row on every build; nothing selected is the common
    // case and needs no scan of the message list.
    if (selected.isEmpty) return false;
    if (selected.any(
      (item) => _messageIdentity(item) == _messageIdentity(message),
    )) {
      return true;
    }

    final group = IsmChatMessageFrameCache.of(_controller.messages)
        .mediaGroupFor(message);
    if (group.length < 2 ||
        !IsmChatMediaGridGrouping.isGridHost(group, message)) {
      return false;
    }
    return group.any(
      (peer) => selected.any(
        (item) => _messageIdentity(item) == _messageIdentity(peer),
      ),
    );
  }

  String _messageIdentity(IsmChatMessageModel message) {
    final messageId = message.messageId ?? '';
    if (messageId.isNotEmpty) {
      return 'id:$messageId';
    }

    final firstAttachment = message.attachments?.isNotEmpty == true
        ? message.attachments!.first
        : null;
    final mediaUrl = firstAttachment?.mediaUrl ?? '';
    final thumbnailUrl = firstAttachment?.thumbnailUrl ?? '';
    return 'tmp:${message.sentAt}:${message.sentByMe}:${message.customType?.value ?? -1}:$mediaUrl:$thumbnailUrl:${message.body}';
  }

  /// Long-press handler shared by message rows and inline media thumbnails.
  ///
  /// [preview] replaces the message bubble in the focus overlay — e.g. thread
  /// rows, which have no bubble. With a [preview], [message] is used as-is
  /// (no media-grid anchor lookup in the channel list).
  Future<void> onMessageLongPress(
    BuildContext context,
    IsmChatMessageModel message, {
    bool showMessageInCenter = false,
    Widget? preview,
  }) async {
    if (showMessageInCenter) return;
    // Pressed inside a thread row (e.g. on its image): open the row's own
    // menu so it previews the whole row, not just the pressed widget.
    if (preview == null && !IsmChatResponsive.isWeb(context)) {
      final threadRow = IsmChatThreadRowScope.maybeOf(context);
      if (threadRow != null) {
        threadRow.onLongPress();
        return;
      }
    }
    if (IsmChatProperties.chatPageProperties.shouldShowHoverHold
            ?.call(context, _controller.conversation, message) ??
        false) {
      return;
    }

    if (message.customType == IsmChatCustomMessageType.deletedForEveryone) {
      if (!_controller.isMessageSeleted) {
        _enterSelection(message, IsmChatMessageSelectionAction.delete);
      }
      return;
    }

    if (IsmChatResponsive.isWeb(context)) return;

    if (!(_controller.conversation?.isChattingAllowed ?? false)) {
      _controller.showDialogCheckBlockUnBlock();
      return;
    }

    if (preview != null) {
      await _controller.showOverlay(context, message, preview: preview);
      return;
    }

    final allMessages = _controller.messages
        .where((msg) => msg.customType != IsmChatCustomMessageType.date)
        .toList();
    final focusMessage =
        IsmChatMediaGridGrouping.focusMenuAnchor(allMessages, message);

    await _controller.showOverlay(context, focusMessage);
  }

  /// Shows overlay for message focus menu (mobile).
  ///
  /// [preview] is drawn in place of the message bubble (see
  /// [IsmChatFocusMenu.preview]).
  Future<void> showOverlay(
    BuildContext context,
    IsmChatMessageModel message, {
    Widget? preview,
  }) async {
    final anchorRect = _focusAnchorRect(context, message);
    await Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, animation, secondary) {
          animation = Tween<double>(begin: 0, end: 1).animate(
            CurvedAnimation(
              parent: animation,
              curve: Curves.easeInOutCubic,
            ),
          );

          return IsmChatFocusMenu(
            message,
            pageController: _controller,
            animation: animation,
            anchorRect: anchorRect,
            preview: preview,
          );
        },
        fullscreenDialog: true,
        opaque: false,
        transitionDuration: IsmChatConstants.transitionDuration,
        reverseTransitionDuration: IsmChatConstants.transitionDuration,
      ),
    );
  }

  /// Where [message]'s bubble sits, in the navigator's coordinates, so the
  /// focus menu can open it in place (WhatsApp-style) instead of re-centering.
  ///
  /// [context] may be the whole row (above the bubble's [Hero]) or a widget
  /// inside the bubble (e.g. an image), so look both ways for the Hero; fall
  /// back to [context]'s own box (e.g. thread tiles have no Hero).
  Rect? _focusAnchorRect(BuildContext context, IsmChatMessageModel message) {
    if (!context.mounted) return null;
    Element? hero;
    bool isBubbleHero(Element element) {
      final widget = element.widget;
      return widget is Hero && widget.tag == message;
    }

    context.visitAncestorElements((element) {
      if (!isBubbleHero(element)) return true;
      hero = element;
      return false;
    });
    if (hero == null) {
      void visit(Element element) {
        if (hero != null) return;
        if (isBubbleHero(element)) {
          hero = element;
          return;
        }
        element.visitChildElements(visit);
      }

      context.visitChildElements(visit);
    }

    final box = (hero ?? context).findRenderObject();
    final navigatorBox = Navigator.of(context).context.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        navigatorBox is! RenderBox) {
      return null;
    }
    return box.localToGlobal(Offset.zero, ancestor: navigatorBox) & box.size;
  }

  /// Shows overlay for message focus menu (web).
  Future<void> showOverlayWeb(
    BuildContext context,
    IsmChatMessageModel message,
    Animation<double> animation,
  ) async {
    final renderBox = context.findRenderObject() as RenderBox;
    final size = renderBox.size;
    final offset = renderBox.localToGlobal(Offset.zero);
    // Get hight of Overlay widget which is rendor on message tap
    var overlayHeight = message.focusMenuList.length * IsmChatDimens.forty +
        (IsmChatProperties.chatPageProperties.features
                .contains(IsmChatFeature.reaction)
            ? IsmChatDimens.percentHeight(.1)
            : 0);

    var isOverFlowing =
        (overlayHeight + offset.dy) > (IsmChatDimens.percentHeight(1));
    var topPosition = offset.dy;
    if (isOverFlowing) {
      topPosition = (IsmChatDimens.percentHeight(1) - overlayHeight) -
          IsmChatDimens.twenty;
    }
    OverlayState? overlayState = Overlay.of(context);
    // Built once. The builder used to wrap `animation` in a new
    // CurvedAnimation on every frame, so the chain (and the status listeners
    // it adds to the hold controller) grew each frame and the curve was
    // applied again and again, turning the open animation into a jump.
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeInOutCubic,
    );
    // Never stack a second menu over one that is still showing.
    _controller.removeMessageHoldOverlay();
    _controller.messageHoldOverlayEntry = OverlayEntry(
      maintainState: true,
      builder: (context) => Positioned(
        left: message.sentByMe ? null : offset.dx + size.width - 5,
        right: message.sentByMe ? 0 + size.width + 5 : null,
        top: topPosition.isNegative
            ? IsmChatProperties.chatPageProperties.header?.height?.call(
                    IsmChatConfig.kNavigatorKey.currentContext ??
                        IsmChatConfig.context,
                    IsmChatUtility.chatPageController.conversation!) ??
                IsmChatDimens.appBarHeight
            : topPosition,
        child: Material(
          color: Colors.transparent,
          child: AnimatedBuilder(
            animation: curved,
            builder: (_, child) => IsmChatFocusMenu(
              message,
              pageController: _controller,
              animation: curved,
            ),
          ),
        ),
      ),
    );
    overlayState.insert(_controller.messageHoldOverlayEntry!);
  }

  /// Gets the display body text for a reply message.
  String getMessageBody(IsmChatMessageModel? replayMessage) {
    if (replayMessage?.isGifMessage == true) {
      return IsmChatStrings.gif;
    }
    if (replayMessage?.isStickerMessage == true) {
      return IsmChatStrings.sticker;
    }
    if (replayMessage?.customType == IsmChatCustomMessageType.location) {
      return IsmChatStrings.location;
    } else if (replayMessage?.customType == IsmChatCustomMessageType.contact) {
      return IsmChatStrings.contact;
    } else if (replayMessage?.customType ==
        IsmChatCustomMessageType.plainText) {
      // Quote shows the caption, else "Plain Text" — never the raw block.
      final caption = replayMessage?.plainTextCaption ?? '';
      return caption.isNotEmpty ? caption : IsmChatStrings.plainText;
    } else if (replayMessage?.customType ==
        IsmChatCustomMessageType.oneToOneCall) {
      return (replayMessage?.callDurations?.length != 1 ||
              replayMessage?.action == IsmChatActionEvents.meetingCreated.name)
          ? '${replayMessage?.meetingType == 0 ? 'Voice' : 'Video'} call'
          : 'Missed ${replayMessage?.meetingType == 0 ? 'voice' : 'video'} call';
    } else {
      final body = replayMessage?.body.trim() ?? '';
      if (body.isNotEmpty) {
        return body;
      }
      final caption = replayMessage?.metaData?.caption?.trim() ?? '';
      if (caption.isNotEmpty) {
        return caption;
      }
      return _replyPreviewBodyForEmptyAttachment(replayMessage);
    }
  }

  /// Reply strip label when the wire [body] is empty (attachment placeholders).
  String _replyPreviewBodyForEmptyAttachment(IsmChatMessageModel? message) {
    if (message == null) {
      return '';
    }
    if (message.isGifMessage) {
      return IsmChatStrings.gif;
    }
    if (message.isStickerMessage) {
      return IsmChatStrings.sticker;
    }
    switch (message.customType) {
      case IsmChatCustomMessageType.image:
        return IsmChatStrings.image;
      case IsmChatCustomMessageType.video:
        return IsmChatStrings.video;
      case IsmChatCustomMessageType.audio:
        return 'Audio';
      case IsmChatCustomMessageType.file:
        return IsmChatStrings.document;
      case IsmChatCustomMessageType.location:
        return IsmChatStrings.location;
      case IsmChatCustomMessageType.contact:
        return IsmChatStrings.contact;
      case IsmChatCustomMessageType.multipleAttachments:
        return message.multipleAttachmentsPreviewLabel;
      default:
        return '';
    }
  }

  /// Gets the parent message URL for display in reply preview.
  String? getParentMessageUrl(IsmChatMessageModel? replayMessage) {
    if (replayMessage == null) return null;
    final customType = replayMessage.customType;
    switch (customType) {
      case IsmChatCustomMessageType.audio:
      case IsmChatCustomMessageType.file:
      case IsmChatCustomMessageType.multipleAttachments:
        return replayMessage.attachments?.firstOrNull?.name;
      case IsmChatCustomMessageType.contact:
        return replayMessage.metaData?.contacts?.firstOrNull?.contactIdentifier;
      case IsmChatCustomMessageType.location:
      case IsmChatCustomMessageType.image:
        return replayMessage.attachments?.firstOrNull?.mediaUrl;
      case IsmChatCustomMessageType.video:
        return replayMessage.attachments?.firstOrNull?.thumbnailUrl;
      default:
        return replayMessage.body;
    }
  }

  /// Gets message information and displays it.
  Future<void> getMessageInformation(
    IsmChatMessageModel message,
  ) async {
    unawaited(Future.wait<dynamic>(
      [
        _controller.getMessageReadTime(message),
        _controller.getMessageDeliverTime(message),
      ],
    ));
    if (IsmChatResponsive.isWeb(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context)) {
      _controller.conversationController.message = message;
      _controller.conversationController.isRenderChatPageaScreen =
          IsRenderChatPageScreen.messgaeInfoView;
    } else {
      await IsmChatRoute.goToRoute(IsmChatMessageInfo(
        message: message,
        isGroup: _controller.conversation?.isGroup ?? false,
      ));
    }
  }

  /// Opens a single file attachment (document row download / file message).
  Future<void> openFileAttachment(AttachmentModel attachment) async {
    var localPath = attachment.mediaUrl;
    if (localPath == null || localPath.isEmpty) {
      return;
    }
    try {
      if (!kIsWeb) {
        final path = await IsmChatUtility.makeDirectoryWithUrl(
          urlPath: attachment.mediaUrl ?? '',
          fileName: attachment.name ?? '',
        );

        if (path.path.isNotEmpty) {
          localPath = path.path;
        }
      }

      if (kIsWeb) {
        if (localPath.isValidUrl) {
          IsmChatBlob.fileDownloadWithUrl(localPath);
        } else {
          IsmChatBlob.fileDownloadWithBytes(
            localPath.strigToUnit8List,
            downloadName: attachment.name,
          );
        }
      } else {
        await OpenFilex.open(localPath);
      }
    } catch (e) {
      IsmChatLog.error('$e');
    }
  }

  bool _isMessageBlurredForMediaPreview(IsmChatMessageModel item) =>
      IsmChatProperties.chatPageProperties.isShowMessageBlur
              ?.call(
                IsmChatConfig.kNavigatorKey.currentContext ??
                    IsmChatConfig.context,
                item,
              )
              .shouldBlured ??
          false;

  /// Channel timeline + open thread replies for swipe preview (no audio).
  ///
  /// Thread-only media lives on the open thread panel's reply list, not on the
  /// channel timeline — see `docs/THREADS.md` and `IsmChatThreadCoordinator`.
  List<IsmChatMessageModel> _mediaGalleryForPreview() {
    final channel = expandMediaGalleryItems(
      _controller.messages,
      includeAudio: false,
    );
    var merged = channel;
    if (IsmChatThreadCoordinator.isEnabled) {
      final thread = IsmChatThreadController.instance;
      final convId = (_controller.conversation?.conversationId ?? '').trim();
      if (thread != null && thread.conversationId == convId) {
        merged = IsmChatThreadCoordinator.mergeMediaGalleryItems(
          channel,
          IsmChatThreadCoordinator.mediaGalleryItemsFromThreadReplies(
            thread.replies,
          ),
        );
      }
    }
    return merged
        .where((item) => !_isMessageBlurredForMediaPreview(item))
        .toList();
  }

  /// Preview list for a single message when it is not in the merged gallery.
  List<IsmChatMessageModel> _singleMessageMediaGallery(
    IsmChatMessageModel message,
  ) {
    final bubble = message.threadPanelBubbleType;
    final row =
        bubble != null ? message.copyWith(customType: bubble) : message;
    return row
        .toMediaGalleryItems(includeAudio: false)
        .where((item) => !_isMessageBlurredForMediaPreview(item))
        .toList();
  }

  Future<void> _openGalleryForMessage(
    IsmChatMessageModel message, {
    int? attachmentIndex,
  }) async {
    var mediaList = _mediaGalleryForPreview();
    var selectedIndex = mediaList.isEmpty
        ? -1
        : indexInMediaGallery(
            mediaList,
            message,
            attachmentIndex: attachmentIndex,
          );

    if (selectedIndex < 0) {
      final fallback = _singleMessageMediaGallery(message);
      if (fallback.isEmpty) {
        return;
      }
      mediaList = fallback;
      if (attachmentIndex != null &&
          attachmentIndex >= 0 &&
          attachmentIndex < fallback.length) {
        selectedIndex = attachmentIndex;
      } else {
        selectedIndex = indexInMediaGallery(fallback, message,
            attachmentIndex: attachmentIndex);
        if (selectedIndex < 0) {
          selectedIndex = 0;
        }
      }
    }

    final previewMeta = mediaList[selectedIndex];
    await _openMediaPreviewList(
      mediaList: mediaList,
      selectedIndex: selectedIndex,
      message: previewMeta,
    );
  }

  /// Media preview for tiles inside one [multipleAttachments] message.
  void tapForMediaPreviewAttachments(
    IsmChatMessageModel parent,
    int attachmentIndex,
  ) async {
    if (attachmentIndex < 0) {
      return;
    }
    await _openGalleryForMessage(
      parent,
      attachmentIndex: attachmentIndex,
    );
  }

  Future<void> _openMediaPreviewList({
    required List<IsmChatMessageModel> mediaList,
    required int selectedIndex,
    required IsmChatMessageModel message,
  }) async =>
      IsmChatThreadCoordinator.openMediaPreviewList(
        mediaList: mediaList,
        selectedIndex: selectedIndex,
        message: message,
      );

  /// Taps for media preview from a message.
  void tapForMediaPreview(IsmChatMessageModel message) async {
    final bubble = message.threadPanelBubbleType ?? message.customType;
    if ([IsmChatCustomMessageType.image, IsmChatCustomMessageType.video]
        .contains(bubble)) {
      await _openGalleryForMessage(message);
    } else if (bubble == IsmChatCustomMessageType.file) {
      final attachment = message.attachments?.firstOrNull;
      if (attachment == null) {
        return;
      }
      await openFileAttachment(attachment);
    } else if (bubble == IsmChatCustomMessageType.multipleAttachments) {
      final layout = message.multipleAttachmentLayout;
      if (layout == MultipleAttachmentLayout.mediaGrid) {
        await _openGalleryForMessage(message, attachmentIndex: 0);
      } else if (layout == MultipleAttachmentLayout.documentList) {
        // Each document row handles its own tap; avoid opening the first file only.
        return;
      }
    } else if (bubble == IsmChatCustomMessageType.audio) {
      await IsmChatContextWidget.showDialogContext(
        content: AudioPreview(
          message: message,
        ),
      );
    } else if (bubble == IsmChatCustomMessageType.contact) {
      await IsmChatRoute.goToRoute(
        IsmChatContactsInfoView(
          contacts: message.contacts,
        ),
      );
    } else if (bubble == IsmChatCustomMessageType.plainText) {
      await IsmChatPlainTextView.open(message.body);
    }
  }

  /// Taps for media preview from message metadata (reply).
  void tapForMediaPreviewWithMetaData(IsmChatMessageModel message) async {
    final parentType = message.metaData?.replyMessage?.parentMessageMessageType;
    if ([IsmChatCustomMessageType.image, IsmChatCustomMessageType.video]
            .contains(parentType) ||
        parentType == IsmChatCustomMessageType.multipleAttachments) {
      await _openGalleryForMessage(message);
    } else if (message.metaData?.replyMessage?.parentMessageMessageType ==
        IsmChatCustomMessageType.file) {
      var localPath = message.attachments?.firstOrNull?.mediaUrl;
      if (localPath == null) {
        return;
      }
      try {
        if (!kIsWeb) {
          final path = await IsmChatUtility.makeDirectoryWithUrl(
              urlPath: message.attachments?.firstOrNull?.mediaUrl ?? '',
              fileName: message.attachments?.firstOrNull?.name ?? '');

          if (path.path.isNotEmpty) {
            localPath = path.path;
          }
        }

        if (kIsWeb) {
          if (localPath.isValidUrl) {
            IsmChatBlob.fileDownloadWithUrl(localPath);
          } else {
            IsmChatBlob.fileDownloadWithBytes(
              localPath.strigToUnit8List,
              downloadName: message.attachments?.firstOrNull?.name,
            );
          }
        } else {
          await OpenFilex.open(localPath);
        }
      } catch (e) {
        IsmChatLog.error('$e');
      }
    } else if (message.customType == IsmChatCustomMessageType.audio) {
      await IsmChatContextWidget.showDialogContext(
        content: AudioPreview(
          message: message,
        ),
      );
    } else if (message.metaData?.replyMessage?.parentMessageMessageType ==
        IsmChatCustomMessageType.contact) {
      await IsmChatRoute.goToRoute(
        IsmChatContactsInfoView(
          contacts: message.contacts,
        ),
      );
    }
  }
}
