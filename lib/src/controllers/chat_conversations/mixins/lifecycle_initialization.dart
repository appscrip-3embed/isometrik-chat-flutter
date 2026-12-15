part of '../chat_conversations_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// Lifecycle and initialization mixin for IsmChatConversationsController.
///
/// This mixin contains methods related to controller lifecycle (onInit, onClose, dispose)
/// and initialization tasks like generating reaction lists.
mixin IsmChatConversationsLifecycleInitializationMixin on GetxController {
  /// Gets the controller instance.
  IsmChatConversationsController get _controller =>
      this as IsmChatConversationsController;

  /// Initializes the controller, sets up internet connectivity, fetches user data, conversations, and background assets.
  @override
  onInit() async {
    super.onInit();
    _controller.intilizedContrller = false;
    // Each step is isolated: one failure (e.g. the profile request on first
    // login) used to skip everything after it — list load, pending-message
    // flush and the MQTT health check — and surfaced as an uncaught error.
    await _initStep('connectivity', () async => _controller._isInterNetConnect());
    await _initStep('reactions', () async => _generateReactionList());
    // Cached conversations first so the list renders before user/API work.
    await _initStep('conversations from DB', _controller.getConversationsFromDB);
    await _initStep('drafts', () async {
      _controller.conversationDrafts.assignAll(
        await IsmChatConfig.dbWrapper?.getAllDrafts() ?? {},
      );
    });
    await _initStep('user details', () async {
      var users = await IsmChatConfig.dbWrapper?.userDetailsBox
          .get(IsmChatStrings.userData);
      if (users != null) {
        _controller.userDetails = UserDetails.fromJson(users);
      }
      // Refresh from API when cache is missing or has no first/last name —
      // needed so FCM notificationTitle can use full name for 1:1 chats.
      final cachedFullName =
          '${_controller.userDetails?.metaData?.firstName ?? ''} ${_controller.userDetails?.metaData?.lastName ?? ''}'
              .trim();
      if (users == null || cachedFullName.isEmpty) {
        await _controller.getUserData();
      }
    });
    await _initStep('conversations from API', _controller.getChatConversations);
    await _initStep('unread counts', () async {
      if (Get.isRegistered<IsmChatMqttController>()) {
        final mqttController = Get.find<IsmChatMqttController>();
        await Future.wait([
          mqttController.getChatConversationsUnreadCount(),
          mqttController.getUserMessges(
            senderIds: [
              IsmChatConfig.communicationConfig.userConfig.userId.isNotEmpty
                  ? IsmChatConfig.communicationConfig.userConfig.userId
                  : _controller.userDetails?.userId ?? ''
            ],
          ),
        ]);
      }
    });
    await _initStep('background assets', _controller.getBackGroundAssets);
    unawaited(_initStep('blocked users', _controller.getBlockUser));
    _controller
      ..intilizedContrller = true
      ..scrollListener();
    unawaited(_initStep('pending messages', _controller.sendPendingMessgae));
    unawaited(_initStep('storage usage', IsmChat.i.getStorageUsage));
    _controller.startMqttHealthCheckForChatList();
  }

  Future<void> _initStep(String label, Future<Object?> Function() step) async {
    try {
      await step();
    } catch (e, st) {
      IsmChatLog.error('Chat list init step "$label" failed: $e', st);
      // Errors already emitted by the API wrapper are skipped (deduped).
      if (!IsmChatSdkEvents.wasReported(e)) {
        IsmChatSdkEvents.markReported(e);
        IsmChatSdkEvents.internal(
          'chat_list_init_step_failed',
          isError: true,
          error: e,
          stackTrace: st,
        );
      }
    }
  }

  /// Cleans up resources when the controller is closed.
  @override
  void onClose() {
    onDispose();
    super.onClose();
  }

  /// Disposes of the controller and its resources.
  @override
  void dispose() {
    onDispose();
    super.dispose();
  }

  bool _resourcesDisposed = false;

  /// Custom dispose method to clean up specific resources.
  void onDispose() {
    // Both onClose and dispose land here; disposing twice throws.
    if (_resourcesDisposed) return;
    _resourcesDisposed = true;
    _controller.stopMqttHealthCheckForChatList();
    _controller.conversationScrollController.dispose();
    _controller.searchConversationScrollController.dispose();
    _controller.connectivitySubscription?.cancel();
    _controller.connectivitySubscription = null;
    _controller.searchConversationTEC.dispose();
    _controller.globalSearchController.dispose();
    _controller.addGrouNameController.dispose();
    _controller.userSearchNameController.dispose();
    _controller.userNameController.dispose();
    _controller.userEmailController.dispose();
  }

  /// Generates a list of emoji reactions for the chat application.
  void _generateReactionList() {
    _controller.reactions
      ..clear()
      ..addAll(IsmChatEmoji.values
          .expand((typesOfEmoji) => defaultEmojiSet.expand((categoryEmoji) =>
              categoryEmoji.emoji
                  .where((emoji) => typesOfEmoji.emojiKeyword == emoji.name)))
          .toList());
  }
}
