part of '../isometrik_chat_flutter.dart';

/// Notification handling mixin for IsmChatDelegate.
///
/// This mixin contains methods related to handling push notifications
/// and navigating to conversations from notification taps.
mixin IsmChatDelegateNotificationMixin {
  /// True between [IsmChatDelegate.initialize] and [IsmChatDelegate.logout].
  static bool _chatSessionOpen = false;

  /// A tap that arrived before the first [IsmChatDelegate.initialize].
  ///
  /// Hosts call [handleNotificationPayload] from FCM `getInitialMessage()`
  /// while the app is still starting, before the user session (and so the
  /// SDK) is set up. Touching the controllers then read uninitialized config
  /// and the tap was lost. Only the latest tap is kept.
  static Object? _queuedNotificationPayload;
  static DateTime? _queuedNotificationAt;

  /// How long a queued cold-start tap stays valid, so it is not replayed
  /// into a session that started much later (for example after a manual
  /// login).
  static const Duration _queuedNotificationTtl = Duration(minutes: 2);

  /// Handles notification tap/payload and navigates to the chat conversation.
  ///
  /// This method should be called when a push notification is tapped.
  /// It extracts the conversationId from the notification data and navigates to that conversation.
  ///
  /// Parameters:
  /// - `notificationData`: The notification payload: FCM `RemoteMessage.data`,
  ///   any map, or a JSON object string (local notifications). Expected to
  ///   contain a `conversationId` key. Nested values such as `senderInfo` may
  ///   be JSON strings, as FCM delivers every data value as a string.
  ///
  /// Taps received before [IsmChatDelegate.initialize] (cold start) are kept
  /// and handled once initialization completes. Taps received after
  /// [IsmChatDelegate.logout] are ignored.
  ///
  /// Example:
  /// ```dart
  /// // In your notification tap handler
  /// FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
  ///   IsmChat.i.handleNotificationPayload(message.data);
  /// });
  /// ```
  Future<void> handleNotificationPayload(
    dynamic notificationData,
  ) async {
    try {
      if (!_chatSessionOpen) {
        if (IsmChatConfig.configInitilized) {
          // Logged out. The config still holds the previous user's
          // credentials: opening a chat now would show their data.
          IsmChatLog.error(
              'handleNotificationPayload ignored: no active chat session');
          return;
        }
        _queuedNotificationPayload = notificationData;
        _queuedNotificationAt = DateTime.now();
        IsmChatLog.info(
            'handleNotificationPayload: SDK not initialized yet; the tap is handled after initialize()');
        return;
      }

      final payload = ismReadMap(notificationData);
      if (payload == null) {
        IsmChatLog.error(
            'handleNotificationPayload: Invalid payload type: ${notificationData.runtimeType}');
        return;
      }

      final conversationId =
          ismReadString(payload['conversationId'])?.trim() ?? '';
      if (conversationId.isEmpty) {
        IsmChatLog.error(
            'handleNotificationPayload: conversationId not found in notification data. Available keys: ${payload.keys.toList()}');
        await _openChatWithNotificationSender(payload);
        return;
      }

      // Ensure controllers are initialized. Get.put registers synchronously;
      // the previous unbounded poll never returned when it did not.
      if (!IsmChatUtility.conversationControllerRegistered) {
        IsmChatCommonBinding().dependencies();
        IsmChatConversationsBinding().dependencies();
      }
      if (!IsmChatUtility.conversationControllerRegistered) {
        IsmChatLog.error(
            'handleNotificationPayload: the chat list controller is not available');
        return;
      }

      final conversationController = IsmChatUtility.conversationController;

      // In-memory list, then the local database.
      var conversation = conversationController.getConversation(conversationId);
      conversation ??=
          await IsmChatConfig.dbWrapper?.getConversation(conversationId);

      // Not cached (fresh install, or the chat started while the app was
      // closed): the conversation holding the newest message is on the
      // first page of the server list.
      if (conversation == null) {
        try {
          await conversationController.getChatConversations();
          conversation = conversationController.getConversation(conversationId);
        } catch (e, st) {
          IsmChatLog.error(
              'handleNotificationPayload: refreshing conversations failed: $e',
              st);
        }
      }

      if (conversation == null) {
        // A group tap must never open a 1:1 chat with whoever sent it.
        final opened = !_isGroupNotification(payload) &&
            await _openChatWithNotificationSender(payload);
        if (!opened) {
          IsmChatLog.error(
              'handleNotificationPayload: Could not find or create conversation for id: $conversationId');
        }
        return;
      }

      // Awaited: the old cascade awaited the controller itself, so the chat
      // page could open before the selection was applied.
      await conversationController.updateLocalConversation(conversation);

      // Call onChatTap callback if available
      final context = IsmChatConfig.contextOrNull;
      if (context != null && context.mounted) {
        IsmChatProperties.conversationProperties.onChatTap
            ?.call(context, conversation);
      }

      // Navigate to chat page
      await conversationController.goToChatPage();
    } catch (e, stackTrace) {
      IsmChatLog.error('handleNotificationPayload error: $e', stackTrace);
    }
  }

  /// Marks the chat session open. Called by `initialize()` once the config is
  /// applied, before its first await.
  void _onChatSessionStarted() => _chatSessionOpen = true;

  /// Marks the chat session closed and drops a tap queued for it. Called by
  /// `logout()`.
  void _onChatSessionEnded() {
    _chatSessionOpen = false;
    _queuedNotificationPayload = null;
    _queuedNotificationAt = null;
  }

  /// Handles a tap queued before the first `initialize()`. Called once
  /// `initialize()` completes.
  void _replayQueuedNotification() {
    final payload = _queuedNotificationPayload;
    final queuedAt = _queuedNotificationAt;
    _queuedNotificationPayload = null;
    _queuedNotificationAt = null;
    if (payload == null || queuedAt == null) return;
    if (DateTime.now().difference(queuedAt) > _queuedNotificationTtl) {
      IsmChatLog.info(
          'handleNotificationPayload: dropped an expired tap queued before initialize()');
      return;
    }
    // Hosts usually navigate to their home screen right after initialize()
    // returns. Wait a frame so the chat page is pushed on top of it.
    unawaited(
      WidgetsBinding.instance.endOfFrame
          .then((_) => handleNotificationPayload(payload))
          .catchError((Object e, StackTrace st) {
        IsmChatLog.error('Replaying a queued notification tap failed: $e', st);
      }),
    );
  }

  /// Whether the payload marks a group conversation. FCM data values are
  /// strings, so `"true"` counts.
  static bool _isGroupNotification(Map<String, dynamic> payload) {
    bool isTrue(Object? value) =>
        value == true || (value is String && value.toLowerCase() == 'true');
    final details = ismReadMap(payload['conversationDetails']);
    return isTrue(payload['isGroup']) || isTrue(details?['isGroup']);
  }

  /// Opens the 1:1 chat with the notification's sender, if the payload names
  /// one. Returns false when it does not.
  ///
  /// `senderInfo` arrives as JSON text in FCM data, and MQTT message events
  /// carry flat `senderId` / `senderName` keys; both are read. The old code
  /// called `containsKey` on the raw argument, which threw for the JSON
  /// strings local notifications pass.
  Future<bool> _openChatWithNotificationSender(
    Map<String, dynamic> payload,
  ) async {
    final senderInfo = ismReadMap(payload['senderInfo']);
    String read(String infoKey, String flatKey) =>
        (ismReadString(senderInfo?[infoKey]) ??
                ismReadString(payload[flatKey]) ??
                '')
            .trim();

    final userId = read('userId', 'senderId');
    if (userId.isEmpty ||
        userId == IsmChatConfig.communicationConfig.userConfig.userId) {
      return false;
    }
    final online = senderInfo?['online'];
    IsmChatLog.info(
        'handleNotificationPayload: Opening the chat with the sender');
    await (this as IsmChatDelegate).chatFromOutside(
      name: read('userName', 'senderName'),
      userIdentifier: read('userIdentifier', 'senderIdentifier'),
      userId: userId,
      online: online == true || online == 'true',
      profileImageUrl: read('userProfileImageUrl', 'senderProfileImageUrl'),
    );
    return true;
  }
}
