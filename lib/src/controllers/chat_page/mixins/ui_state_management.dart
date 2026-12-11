part of '../chat_page_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// UI state management mixin for IsmChatPageController.
///
/// This mixin handles UI state toggles, dialogs, and UI-related operations.
mixin IsmChatPageUiStateManagementMixin on GetxController {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  /// Toggles the emoji board visibility.
  void toggleEmojiBoard([
    bool? showEmoji,
    bool focusKeyboard = true,
  ]) {
    if (showEmoji ?? _controller.showEmojiBoard) {
      if (focusKeyboard) {
        IsmChatComposerKeyboard.show(
          _controller.messageFocusNode,
          overPanel: _controller.isComposerPanelOpen,
        );
      }
    } else if (showEmoji == null) {
      IsmChatComposerKeyboard.hideBehindPanel(
        () => _controller.isComposerPanelOpen,
      );
    } else {
      IsmChatUtility.hideKeyboard();
    }
    _controller.showEmojiBoard = showEmoji ?? !_controller.showEmojiBoard;
    if (_controller.showEmojiBoard) {
      // Same keyboard-height area: swapping panels doesn't move the composer.
      _controller.showAttachmentBoard = false;
    }
  }

  /// Toggles the web attachment overlay visibility.
  void toggleAttachment() {
    _controller.showAttachment = !_controller.showAttachment;
  }

  /// Opens or closes the inline attachment panel ([IsmChatAttachmentBoard])
  /// in the keyboard area below the mobile composer.
  ///
  /// Opening hides the keyboard and the emoji board. Closing with
  /// [focusKeyboard] brings the keyboard back in the panel's place
  /// ([IsmChatComposerPanelSlot] keeps the transition jump-free).
  void toggleAttachmentBoard([
    bool? show,
    bool focusKeyboard = true,
  ]) {
    final open = show ?? !_controller.showAttachmentBoard;
    if (open) {
      IsmChatComposerKeyboard.hideBehindPanel(
        () => _controller.isComposerPanelOpen,
      );
      _controller.showEmojiBoard = false;
    } else if (focusKeyboard && _controller.showAttachmentBoard) {
      IsmChatComposerKeyboard.show(
        _controller.messageFocusNode,
        overPanel: true,
      );
    }
    _controller.showAttachmentBoard = open;
  }

  /// Closes the emoji and attachment panels without raising the keyboard
  /// (back press, tap outside, recording).
  void closeComposerPanels() {
    if (_controller.showAttachmentBoard) {
      _controller.showAttachmentBoard = false;
    }
    if (_controller.showEmojiBoard) {
      _controller.showEmojiBoard = false;
    }
  }

  /// Focuses the composer (reply, edit). An open panel is replaced by the
  /// keyboard in place.
  void focusComposer() {
    IsmChatComposerKeyboard.show(
      _controller.messageFocusNode,
      overPanel: _controller.isComposerPanelOpen,
    );
    closeComposerPanels();
  }

  /// Composer field tap: swaps an open panel for the keyboard. The focus
  /// listener alone misses this when the field already has focus.
  void onComposerFieldTap() {
    if (!_controller.isComposerPanelOpen) return;
    IsmChatComposerKeyboard.prepareShowOverPanel(_controller.messageFocusNode);
    closeComposerPanels();
  }

  /// Default mobile paperclip: opens the attachment panel, or swaps it back
  /// for the keyboard when it is already open.
  Future<void> onAttachmentButtonPressed(BuildContext context) async {
    if (_controller.showAttachmentBoard) {
      toggleAttachmentBoard(false);
      return;
    }
    if (!await canOpenAttachmentPicker(context)) return;
    toggleAttachmentBoard(true);
  }

  /// Composer camera button (next to mic/send): same checks as the
  /// attachment button, then opens the camera directly.
  Future<void> onCameraButtonPressed(BuildContext context) async {
    if (!await canOpenAttachmentPicker(context)) return;
    closeComposerPanels();
    onAttachmentBoardItemTapped(IsmChatAttachmentType.camera);
  }

  /// Tile tap in the attachment panel: closes the panel, then starts the
  /// picked flow after the frame (launching a native picker mid-rebuild
  /// flickers on iOS).
  void onAttachmentBoardItemTapped(IsmChatAttachmentType attachmentType) {
    toggleAttachmentBoard(false, false);
    IsmChatUtility.doLater(() => onBottomAttachmentTapped(attachmentType));
  }

  /// Handles bottom attachment type selection.
  void onBottomAttachmentTapped(
    IsmChatAttachmentType attachmentType,
  ) async {
    switch (attachmentType) {
      case IsmChatAttachmentType.camera:
        final initialize = await _controller.initializeCamera();
        if (initialize) {
          IsmChatResponsive.isWeb(IsmChatConfig.kNavigatorKey.currentContext ??
                  IsmChatConfig.context)
              ? _controller.isCameraView = true
              : IsmChatRoute.goToRoute(const IsmChatCameraView());
        }

        break;
      case IsmChatAttachmentType.gallery:
        _controller.mediaProcessingGeneration++;
        _controller.isProcessingMedia = false;
        _controller.webMedia.clear();
        _controller.getMedia();
        break;
      case IsmChatAttachmentType.document:
        _controller.sendDocument(
          conversationId: _controller.conversation?.conversationId ?? '',
          userId: _controller.conversation?.opponentDetails?.userId ?? '',
        );
        break;
      case IsmChatAttachmentType.location:
        _controller.textEditingController.clear();
        if (IsmChatLocationModule.isRegistered) {
          await IsmChatLocationModule.openLocationPicker();
        } else {
          await IsmChatRoute.goToRoute(const IsmChatBuiltinLocationPicker());
        }
        break;
      case IsmChatAttachmentType.contact:
        // Avoid re-entrancy: if a previous permission/contact fetch is still
        // running, ignore the tap. This prevents the attachment from appearing
        // "stuck" after a failed attempt + back navigation.
        if (_controller.isFetchingContacts) return;

        _controller.isFetchingContacts = true;
        _controller.contactList.clear();
        _controller.contactSelectedList.clear();
        _controller.textEditingController.clear();
        _controller.isSearchSelect = false;
        _controller.isLoadingContact = false; // false => show loader in UI
        try {
          // flutter_contacts 2.x: read permission is requested through
          // FlutterContacts.permissions. `has` is true for granted and limited.
          // Fall back to permission_handler for legacy behavior.
          await FlutterContacts.permissions.request(PermissionType.read);
          final granted =
              await FlutterContacts.permissions.has(PermissionType.read) ||
                  await IsmChatUtility.requestPermission(Permission.contacts);
          if (!granted) {
            // If the permission is blocked (user hit "Don't allow" previously),
            // show a guided dialog that takes them to Settings.
            await IsmChatUtility.showSettingsDialogIfPermanentlyDenied(
              Permission.contacts,
              title: IsmChatStrings.contactsPermissionBlockedTitle,
              message: IsmChatStrings.contactsPermissionBlockedMessage,
            );
            return;
          }

          unawaited(IsmChatRoute.goToRoute(const IsmChatContactView()));

          // 2.x replaced getContacts(withProperties:, withPhoto:) with getAll.
          // Thumbnail is enough for the picker avatar; full-size photos are not
          // loaded. See [IsmChatDeviceContactExtension.avatarBytes].
          final contacts = await FlutterContacts.getAll(
            properties: {
              ContactProperty.name,
              ContactProperty.phone,
              ContactProperty.photoThumbnail,
            },
          );
          for (final x in contacts) {
            if (x.phones.isEmpty) continue;
            final number = x.phones.first.number;
            final isEmailLike = number.contains('@') && number.contains('.com');
            if (isEmailLike || x.safeDisplayName.isEmpty) continue;

            final isContactContain = _controller.contactList.any(
              (element) => element.contact.phones.first.number == number,
            );
            if (!isContactContain) {
              _controller.contactList.add(
                SelectedContact(isConotactSelected: false, contact: x),
              );
            }
          }
        } catch (e, st) {
          IsmChatLog.error('Contact picker failed: $e', st);
        } finally {
          _controller.searchContactList = List.from(_controller.contactList);
          if (_controller.contactList.isEmpty) {
            // true => show "no contacts" state in contact screen
            _controller.isLoadingContact = true;
          }
          _controller.commonController
              .handleSorSelectedContact(_controller.contactList);
          _controller.isFetchingContacts = false;
        }

        break;
    }
  }

  /// Shows the wallpaper selection dialog/bottom sheet.
  void addWallpaper() async {
    if (IsmChatResponsive.isWeb(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context)) {
      await IsmChatContextWidget.showDialogContext(
        content: const IsmChatPageDailog(
          child: ImsChatShowWallpaper(),
        ),
      );
    } else {
      await IsmChatContextWidget.showBottomsheetContext(
        content: const ImsChatShowWallpaper(),
        isDismissible: true,
        isScrollControlled: true,
        enableDrag: true,
        clipBehavior: Clip.antiAliasWithSaveLayer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(IsmChatDimens.ten),
          ),
        ),
      );
    }
  }

  /// Shows the reaction user list dialog/bottom sheet.
  void showReactionUser(
      {required IsmChatMessageModel message,
      required String reactionType,
      required int index}) async {
    _controller.userReactionList.clear();
    if (IsmChatResponsive.isWeb(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context)) {
      await IsmChatContextWidget.showDialogContext(
        content: IsmChatPageDailog(
          child: ImsChatShowUserReaction(
            message: message,
            reactionType: reactionType,
            index: index,
          ),
        ),
      );
    } else {
      await IsmChatContextWidget.showBottomsheetContext(
        content: ImsChatShowUserReaction(
          message: message,
          reactionType: reactionType,
          index: index,
        ),
        isDismissible: true,
        isScrollControlled: true,
        enableDrag: true,
      );
    }
  }

  /// Whether attachments may be picked in this chat: shows the block dialog
  /// when chatting isn't allowed, and asks the host's
  /// [IsmChatPageProperties.isSendMediaAllowed].
  Future<bool> canOpenAttachmentPicker(BuildContext context) async {
    if (!(_controller.conversation?.isChattingAllowed == true)) {
      _controller.showDialogCheckBlockUnBlock();
      return false;
    }
    if (!(await IsmChatProperties.chatPageProperties.isSendMediaAllowed
            ?.call(context, _controller.conversation) ??
        true)) {
      return false;
    }
    return context.mounted;
  }

  /// Opens the attachment bottom sheet (host custom composers and the web
  /// thread composer). The default mobile composer uses the inline panel
  /// instead ([onAttachmentButtonPressed]).
  Future<void> openAttachmentPicker(BuildContext context) async {
    if (!await canOpenAttachmentPicker(context)) {
      return;
    }
    if (!context.mounted) {
      return;
    }
    final attachmentCardTheme =
        IsmChatThemeResolver.attachmentCardFromConfig(context);
    final selectedAttachment =
        await showModalBottomSheet<IsmChatAttachmentType>(
      context: context,
      builder: (context) => const IsmChatAttachmentCard(),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      backgroundColor: attachmentCardTheme.backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(IsmChatDimens.twentyFour),
        ),
      ),
    );
    if (selectedAttachment != null) {
      _controller.onBottomAttachmentTapped(selectedAttachment);
    }
  }

  /// Typing + mention handling used by the default field and host composers.
  void handleComposerTextChanged(String text) {
    if (_controller.chatInputController.text != text) {
      _controller.chatInputController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    if ((_controller.conversation?.conversationId?.isNotEmpty ?? false) &&
        _controller.conversation?.customType != IsmChatStrings.broadcast) {
      _controller.notifyTyping();
      if (IsmChatProperties.chatPageProperties.features
          .contains(IsmChatFeature.mentionMember)) {
        _controller.showMentionsUserList(text);
      }
    }
  }

  /// Shows or hides loader for mobile platforms.
  void showCloseLoaderForMoble({bool showLoader = true}) {
    final isMobile = !IsmChatResponsive.isMobile(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context);
    if (showLoader) {
      if (isMobile) {
        IsmChatUtility.showLoader();
      }
    } else {
      if (isMobile) {
        IsmChatUtility.closeLoader();
      }
    }
  }
}
