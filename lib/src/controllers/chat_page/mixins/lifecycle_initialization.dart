part of '../chat_page_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// Lifecycle and initialization mixin for IsmChatPageController.
///
/// This mixin handles controller lifecycle methods, initialization,
/// and cleanup operations.
mixin IsmChatPageLifecycleInitializationMixin on GetxController {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  @override
  void onInit() {
    super.onInit();
    // Message/conversation loading is triggered from [IsmChatPageView.initState]
    // (mobile route push) and [goToChatPage] (web). The GetX controller survives
    // pop/push, so onInit alone only runs once and is not enough on re-open.
  }

  @override
  void onClose() {
    _controller._dispose();
    super.onClose();
  }

  @override
  void dispose() {
    _controller._dispose();
    super.dispose();
  }

  /// Initializes the chat page controller.
  ///
  /// Sets up all necessary components including:
  /// - Input controllers
  /// - Audio recorder
  /// - Reaction list
  /// - Animations
  /// - Scroll listeners
  /// - Conversation data
  Future<void> startInit({
    bool isBroadcasts = false,
  }) async {
    final generation = ++_controller.chatOpenGeneration;
    // "Show more" expansions last for one visit to a chat.
    IsmChatExpandedTextStore.clear();
    // Save the previous chat's draft before the shared composer is cleared.
    _controller._detachComposerDraft();
    // Stacked chat routes share this controller. Writing Rx (loading, messages)
    // from the new route's initState runs during Navigator.build and makes
    // the underneath GetX call setState → crash. Wait until that frame ends.
    await IsmChatUtility.waitForNextFrame();
    if (generation != _controller.chatOpenGeneration) return;
    if (!IsmChatUtility.chatPageControllerRegistered) return;
    // Per-chat caches keyed by send time. The controller is reused across
    // chats (web), so without this they kept every opened chat's waveforms,
    // image bytes and keys for the whole session.
    _controller._clearPerChatCaches();

    if (!_controller._hasRecorder) {
      _controller
        ..recordVoice = AudioRecorder()
        .._hasRecorder = true;
    }
    _controller
      // Search mode belongs to the chat it was opened in.
      ..closeMessageSearch()
      ..chatInputController.clear()
      ..isActionAllowed = false
      .._generateReactionList()
      .._startAnimated()
      .._scrollListener()
      .._intputAndFocustNode();

    if (_controller.conversationController.currentConversation != null) {
      _controller
        .._currentUser()
        // Always take the *latest* selection from the conversations controller.
        // A late details-API response for an exited group must not leave the
        // chat page stuck on that old conversationId.
        ..conversation = _controller.conversationController.currentConversation
        ..isActionAllowed = false
        ..isCoverationApiDetails = true
        ..canCallCurrentApi = false
        ..isMessagesLoading = true
        ..resetOlderMessagesPaging()
        .._resetUnreadDivider(
          _controller.conversationController.currentConversation,
        );
      // Reset previous chat data before loading another conversation to avoid
      // cross-chat message leakage when controller is reused (e.g. web/tab).
      // Without this, old messages can flash/show in a newly opened chat.
      _controller.messages.clear();
      if (generation != _controller.chatOpenGeneration) return;
      // Re-sync after the yield — another async path may have updated the
      // selected conversation while we were waiting.
      final selected =
          _controller.conversationController.currentConversation;
      if (selected != null &&
          selected.conversationId !=
              _controller.conversation?.conversationId) {
        _controller.conversation = selected;
      }
      try {
        final arguments = Get.arguments as Map<String, dynamic>? ?? {};
        _controller.isBroadcast =
            arguments['isBroadcast'] as bool? ?? isBroadcasts;
      } catch (e, st) {
        // Host route arguments are not a map; the isBroadcasts fallback
        // applies, so this is a breadcrumb, not an error.
        IsmChatLog.info('Chat page arguments ignored: $e');
        IsmChatSdkEvents.internal(
          'chat_page_arguments_invalid',
          isError: false,
          error: e,
          stackTrace: st,
          conversationId: _controller.conversation?.conversationId,
        );
      }
      // Check conversation customType to determine if it's a broadcast
      if (_controller.conversation?.customType == IsmChatStrings.broadcast) {
        _controller.isBroadcast = true;
      }

      // Set isBroadcast from arguments if not already set
      if (!_controller.isBroadcast) {
        _controller.isBroadcast = isBroadcasts;
      }

      if (!await _controller._restoreComposerDraft(
        openGeneration: generation,
      )) {
        return;
      }

      if (_controller.conversation?.conversationId?.isNotEmpty == true) {
        await _controller.callFunctionsWithConversationId(
          _controller.conversation?.conversationId ?? '',
          openGeneration: generation,
        );
      } else {
        await _controller.callFunctions();
      }
      if (generation != _controller.chatOpenGeneration) return;
      // Attempt to flush any pending (clock) messages whenever a chat opens.
      // Previously this only happened on connectivity change; with stable network
      // a stuck pending message would never retry.
      unawaited(
        _controller.conversationController.sendPendingMessgae(
          conversationId: _controller.conversation?.conversationId ?? '',
        ),
      );
      await _controller.sendWithOutSideMessage();
      unawaited(_controller.updateUnreadMessgaeCount());
    }
  }

  /// Set once [_dispose] has run: both [onClose] and [dispose] call it, and
  /// disposing a controller, scroll controller or overlay entry twice throws.
  bool _resourcesDisposed = false;

  /// Remembers what was unread as [conversation] opens, before it is marked
  /// read, for the divider.
  void _resetUnreadDivider(IsmChatConversationModel? conversation) {
    _controller
      ..unreadAtOpen = conversation?.unreadMessagesCount ?? 0
      .._unreadThroughMessageId =
          conversation?.lastMessageDetails?.messageId.trim() ?? ''
      .._unreadDividerKey = null
      .._unreadDividerPlaced = false
      .._unreadDividerAwaitsSync = true;
  }

  void _clearPerChatCaches() {
    _controller
      ..memoryImage.clear()
      ..noises.clear()
      ..globalKeys.clear();
  }

  /// Disposes of all resources used by the controller.
  void _dispose() {
    if (_resourcesDisposed) return;
    _resourcesDisposed = true;
    _controller._disposeComposerDraft();
    IsmChatExpandedTextStore.clear();
    if (_controller.areCamerasInitialized) {
      try {
        _controller._frontCameraController.dispose();
        _controller._backCameraController.dispose();
        _controller.cameraController.dispose();
      } catch (e, st) {
        // Disposal race with the camera plugin; nothing to recover.
        IsmChatLog.info('Camera dispose failed: $e');
        IsmChatSdkEvents.internal(
          'camera_dispose_failed',
          isError: false,
          error: e,
          stackTrace: st,
        );
      }
    }
    _controller.conversationDetailsApTimer?.cancel();
    _controller._messageStatusTimer?.cancel();
    _controller._messageStatusTimer = null;
    _controller._messagesReloadTimer?.cancel();
    _controller._messagesReloadTimer = null;
    _controller._pendingMessagesReloadId = null;
    _controller._clearMessageFlash();
    _controller.messagesScrollController.dispose();
    _controller.searchMessageScrollController.dispose();
    // After the draft was saved above (it reads the composer text).
    _controller.chatInputController.dispose();
    _controller.groupTitleController.dispose();
    _controller.participnatsEditingController.dispose();
    _controller.messageFocusNode.dispose();
    _controller.mediaFocusNode.dispose();
    _controller.pageController.dispose();
    _controller._clearPerChatCaches();
    _controller._disposeMessageSearch();
    // Remove before dispose: disposing an entry that is still inserted
    // throws, and the attachment entry was disposed twice here.
    _controller
      ..removeAttachmentOverlay()
      ..removeMessageHoldOverlay();
    // fabAnimationController is created and disposed by the web composer's
    // attachment button, which owns its ticker.
    _controller.holdController?.dispose();
    _controller.holdController = null;
    _controller.ifTimerMounted();
    // Stops an in-progress recording (mic indicator) and frees the recorder.
    _controller.forRecordTimer?.cancel();
    if (_controller._hasRecorder) {
      _controller._hasRecorder = false;
      unawaited(_controller.recordVoice.dispose());
    }
  }

  /// Sets up the current user details from configuration / loaded profile.
  void _currentUser() {
    final details = _controller.conversationController.userDetails;
    _controller.currentUser = UserDetails(
      userProfileImageUrl: (details?.userProfileImageUrl.isNotEmpty ?? false)
          ? details!.userProfileImageUrl
          : IsmChatConfig.communicationConfig.userConfig.userProfile ?? '',
      userName: (details?.userName.isNotEmpty ?? false)
          ? details!.userName
          : IsmChatConfig.communicationConfig.userConfig.userName ?? '',
      userIdentifier: (details?.userIdentifier.isNotEmpty ?? false)
          ? details!.userIdentifier
          : IsmChatConfig.communicationConfig.userConfig.userEmail ?? '',
      userId: (details?.userId.isNotEmpty ?? false)
          ? details!.userId
          : IsmChatConfig.communicationConfig.userConfig.userId,
      online: false,
      lastSeen: 0,
      metaData: details?.metaData,
    );
  }

  /// Generates the list of available reactions/emojis.
  void _generateReactionList() async {
    _controller.reactions
      ..clear()
      ..addAll(
        IsmChatEmoji.values
            .expand((typesOfEmoji) => defaultEmojiSet.expand((categoryEmoji) =>
                categoryEmoji.emoji
                    .where((emoji) => typesOfEmoji.emojiKeyword == emoji.name)))
            .toList(),
      );
  }

  /// Gets the background asset (color/image) for the conversation.
  void _getBackGroundAsset() {
    final assets =
        _controller.conversationController.userDetails?.metaData?.assetList ??
            [];
    final asset = assets
        .where((e) => e.keys.contains(_controller.conversation?.conversationId))
        .toList();
    if (asset.isNotEmpty) {
      final background = asset.first.values.first;
      if (background.isImage) {
        _controller.backgroundColor = '';
        final imageUrl = background.imageUrl ?? '';
        _controller.backgroundImage =
            imageUrl.isSupportedChatWallpaperUrl ? imageUrl : '';
      } else {
        _controller.backgroundColor = background.color ?? '';
        _controller.backgroundImage = '';
      }
    } else {
      _controller.backgroundColor = '';
      _controller.backgroundImage =
          IsmChatProperties.chatPageProperties.backgroundImageUrl ?? '';
    }
  }

  /// Calls initialization functions when conversation ID is available.
  Future<void> callFunctionsWithConversationId(
    String conversationId, {
    int? openGeneration,
  }) async {
    _controller._getBackGroundAsset();
    if (!_controller.isBroadcast) {
      await _controller.getMessagesFromDB(conversationId);
      if (openGeneration != null &&
          openGeneration != _controller.chatOpenGeneration) {
        return;
      }
      // Do not block message sync on conversation-details. After leaving one
      // group and opening another, a slow/stale details request used to
      // delay `getMessagesFromAPI`, and a stuck `canCallCurrentApi` from the
      // previous chat could skip the fetch entirely — empty screen until re-open.
      await Future.wait([
        _controller.getConverstaionDetails(),
        _controller.getMessagesFromAPI(),
      ]);
      if (openGeneration != null &&
          openGeneration != _controller.chatOpenGeneration) {
        return;
      }
      // The open sync has filled any hole below the newest message.
      _controller._unreadDividerAwaitsSync = false;
      if (!_controller._unreadDividerPlaced) {
        _controller._placeUnreadDivider();
        _controller.update();
      }
      await _controller.getMessageForStatus();
      await _controller.readAllMessages();
      _controller.checkUserStatus();
      unawaited(
        _controller.maybePrefetchOlderMessagesAfterOpen(
          conversationId,
          openGeneration: openGeneration,
        ),
      );
    } else {
      await _controller.getBroadcastMessages(
          isBroadcast: _controller.isBroadcast);
      _controller.isMessagesLoading = false;
    }
  }

  /// Calls initialization functions when conversation ID is not available.
  Future<void> callFunctions() async {
    if (IsmChatResponsive.isWeb(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context)) {
      _controller.messages.clear();
    }
    if (_controller.conversation?.isGroup ?? false) {
      _controller.conversation =
          await _controller.commonController.createConversation(
        conversation: _controller.conversation!,
        conversationType: _controller.conversation?.conversationType ??
            IsmChatConversationType.private,
        userId: [],
        metaData: _controller.conversation?.metaData,
        isGroup: true,
        searchableTags: [
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '',
          _controller.conversation?.chatName ?? ''
        ],
      );
      IsmChatConfig.onConversationCreated?.call(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
        _controller.conversation,
      );

      await _controller.getConverstaionDetails();
      await _controller.getMessagesFromAPI();
      _controller.checkUserStatus();
    } else {
      if (_controller.messages.isEmpty) {
        _controller.messages.add(
          IsmChatMessageModel(
            body: '',
            customType: IsmChatCustomMessageType.conversationCreated,
            sentAt: DateTime.now().millisecondsSinceEpoch,
            sentByMe: true,
          ),
        );
        _controller.messages = _controller.commonController
            .sortMessages(_controller.filterMessages(_controller.messages));
      }
    }
    _controller.isMessagesLoading = false;
  }

  /// Sends messages that were queued from outside the chat context.
  Future<void> sendWithOutSideMessage() async {
    if (_controller.conversation?.outSideMessage != null) {
      await Future.delayed(const Duration(milliseconds: 100));
      if (_controller.conversation?.outSideMessage?.aboutText != null) {
        _controller.sendAboutTextMessage(
          conversationId: _controller.conversation?.conversationId ?? '',
          userId: _controller.conversation?.opponentDetails?.userId ?? '',
          outSideMessage: _controller.conversation?.outSideMessage,
          pushNotifications:
              _controller.conversation?.pushNotifications ?? true,
        );
      } else if (!(_controller
              .conversation?.outSideMessage?.imageUrl.isNullOrEmpty ==
          true)) {
        await _controller.sendMessageWithImageUrl(
          conversationId: _controller.conversation?.conversationId ?? '',
          userId: _controller.conversation?.opponentDetails?.userId ?? '',
          caption: _controller.conversation?.outSideMessage?.caption,
          imageUrl: _controller.conversation?.outSideMessage?.imageUrl ?? '',
        );
      } else if (!(_controller
              .conversation?.outSideMessage?.messageFromOutSide.isNullOrEmpty ==
          true)) {
        _controller.chatInputController.text =
            _controller.conversation?.outSideMessage?.messageFromOutSide ?? '';
        if (_controller.chatInputController.text.isNotEmpty) {
          _controller.sendTextMessage(
            conversationId: _controller.conversation?.conversationId ?? '',
            userId: _controller.conversation?.opponentDetails?.userId ?? '',
            pushNotifications:
                _controller.conversation?.pushNotifications ?? true,
          );
        }
      }
    }
  }

  /// Periodically calls the conversation details API to keep conversation data up-to-date.
  ///
  /// The interval is configurable via [IsmChatPageProperties.conversationDetailsApiInterval]
  /// and defaults to 1 minute if not specified.
  ///
  /// The timer automatically cancels if:
  /// - The chat page controller is no longer registered
  /// - The conversation ID is null or empty
  void checkUserStatus() {
    // Get the configurable interval from properties, defaulting to 1 minute
    final interval =
        IsmChatProperties.chatPageProperties.conversationDetailsApiInterval;

    // Each chat open calls this; cancel the previous timer or they pile up
    // (one details API call per interval per chat ever opened).
    _controller.conversationDetailsApTimer?.cancel();
    _controller.conversationDetailsApTimer = Timer.periodic(
      interval,
      (Timer t) {
        if (!IsmChatUtility.chatPageControllerRegistered) {
          t.cancel();
          _controller.conversationDetailsApTimer?.cancel();
          return;
        }
        // Nothing on screen to refresh while the app is in the background,
        // and each tick downloads the member list (large for big groups).
        // The first tick after resume catches up.
        if (Get.isRegistered<IsmChatMqttController>() &&
            Get.find<IsmChatMqttController>().isAppInBackground) {
          return;
        }
        if (_controller.conversation?.conversationId != null ||
            _controller.conversation?.conversationId?.isNotEmpty == true) {
          _controller.getConverstaionDetails();
        }
      },
    );
  }

  /// Checks if the conversation details API timer is mounted and cancels it if active.
  void ifTimerMounted() {
    final isTimer = _controller.conversationDetailsApTimer == null
        ? false
        : _controller.conversationDetailsApTimer!.isActive;
    if (isTimer) {
      _controller.conversationDetailsApTimer!.cancel();
    }
  }
}
