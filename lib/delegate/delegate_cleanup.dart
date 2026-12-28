part of '../isometrik_chat_flutter.dart';

/// Database and cleanup mixin for IsmChatDelegate.
///
/// This mixin contains methods related to database operations, cleanup,
/// and resource management.
mixin IsmChatDelegateCleanupMixin {
  /// Logs out and cleans up all resources.
  ///
  /// Order matters: this device's push token is removed first (unless
  /// [unregisterPushToken] is false), while the user token is still
  /// configured and before the shared HTTP client is closed (bounded wait,
  /// never throws). Then MQTT and the controllers stop
  /// so no event or in-flight handler writes into the database while (or
  /// after) it is cleared, then the local data is wiped.
  Future<void> logout({bool unregisterPushToken = true}) async {
    // Taps arriving from now on belong to a session that no longer exists.
    // Also makes registerPushToken refuse from here on.
    (this as IsmChatDelegate)._onChatSessionEnded();
    // Pushes for this user must stop reaching this device.
    if (unregisterPushToken) {
      await (this as IsmChatDelegate)._unregisterPushForLogout();
    }
    try {
      IsmChatCallMeetingLiveness.clear();
      IsmChatMarkUnreadCoordinator.reset();
      if (Get.isRegistered<IsmChatMqttController>()) {
        final mqttController = Get.find<IsmChatMqttController>();
        mqttController.mqttHelper
            .unsubscribeTopics(mqttController.subscribedTopics);
      }
      // onClose tears the MQTT client down even while it is reconnecting.
      await _deleteIfRegistered<IsmChatMqttController>();
      await Future.wait([
        _deleteIfRegistered<IsmChatPageController>(tag: IsmChat.i.chatPageTag),
        _deleteIfRegistered<IsmChatConversationsController>(
          tag: IsmChat.i.chatListPageTag,
        ),
        _deleteIfRegistered<IsmChatCommonController>(),
        // Drop cached storage-quota usage/media so the next user starts clean.
        _deleteIfRegistered<IsmChatStorageQuotaController>(),
        // Drop any open thread panel state (replies are memory-only).
        _deleteIfRegistered<IsmChatThreadController>(),
      ]);
      // Aborts the previous account's in-flight requests; the next request
      // opens a new connection.
      IsmChatApiWrapper.closeSharedClient();
      await IsmChatConfig.dbWrapper?.clearChatLocalDb();
      // Decoded local media of the previous account.
      IsmChatLocalBytesCache.clear();
      // Decrypted message bodies and downloaded attachments/wallpapers of
      // the previous account.
      IsmChatUtility.clearDecryptedBodiesCache();
      await IsmChatUtility.clearDownloadedFiles();
    } catch (e, st) {
      IsmChatLog.error('Error $e stackTree $st');
    }
  }

  Future<void> _deleteIfRegistered<T>({String? tag}) async {
    try {
      if (Get.isRegistered<T>(tag: tag)) {
        await Get.delete<T>(tag: tag, force: true);
      }
    } catch (e, st) {
      IsmChatLog.error('logout: deleting $T failed: $e', st);
    }
  }

  /// Disconnects from MQTT.
  Future<void> disconnectMQTT() async {
    if (Get.isRegistered<IsmChatMqttController>()) {
      // Stays disconnected: health checks / connectivity / resume used to
      // reconnect within ~90 s. Safe when already down.
      Get.find<IsmChatMqttController>().disconnectByUser();
    }
  }

  /// Clears the local chat database.
  Future<void> clearChatLocalDb() async {
    await IsmChatConfig.dbWrapper?.clearChatLocalDb();
  }

  /// Deletes a chat conversation.
  Future<void> deleteChat(
    String conversationId, {
    bool deleteFromServer = true,
    bool shouldUpdateLocal = true,
  }) async {
    if (!IsmChatUtility.conversationControllerRegistered) {
      IsmChatLog.error(
        'IsmChat.i.deleteChat ignored: the chat list controller is not initialized',
      );
      return;
    }
    await IsmChatUtility.conversationController.deleteChat(
      conversationId,
      deleteFromServer: deleteFromServer,
      shouldUpdateLocal: shouldUpdateLocal,
    );
  }

  /// Deletes a chat from the database.
  Future<bool> deleteChatFormDB(String isometrickChatId,
      {String conversationId = ''}) async {
    if (!Get.isRegistered<IsmChatMqttController>()) return false;
    return Get.find<IsmChatMqttController>()
        .deleteChatFormDB(isometrickChatId, conversationId: conversationId);
  }

  /// Exits a group conversation.
  Future<void> exitGroup({
    required int adminCount,
    required bool isUserAdmin,
    IsmChatLeaveGroupMode mode = IsmChatLeaveGroupMode.keepHistory,
  }) async {
    if (IsmChatUtility.chatPageControllerRegistered) {
      await IsmChatUtility.chatPageController.leaveGroup(
        adminCount: adminCount,
        isUserAdmin: isUserAdmin,
        mode: mode,
      );
    }
  }

  /// Clears all messages from a conversation.
  Future<void> clearAllMessages(
    String conversationId, {
    bool fromServer = true,
  }) async {
    if (IsmChatUtility.chatPageControllerRegistered) {
      await IsmChatUtility.chatPageController.clearAllMessages(
        conversationId,
        fromServer: fromServer,
      );
    }
  }

  /// Deletes the chat page controller.
  Future<void> deleteChatPageController() async {
    try {
      if (IsmChatUtility.chatPageControllerRegistered) {
        await Get.delete<IsmChatPageController>(
            tag: IsmChat.i.chatPageTag, force: true);
      }
    } catch (e, st) {
      IsmChatLog.error('Error $e stackTree $st');
    }
  }

  /// Deletes the conversation controller.
  Future<void> deleteConversationController() async {
    try {
      if (IsmChatUtility.conversationControllerRegistered) {
        await Get.delete<IsmChatConversationsController>(
            tag: IsmChat.i.chatListPageTag, force: true);
      }
    } catch (e, st) {
      IsmChatLog.error('Error $e stackTree $st');
    }
  }
}
