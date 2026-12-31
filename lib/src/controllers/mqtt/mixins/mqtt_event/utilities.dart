// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Utilities mixin for IsmChatMqttEventMixin.
///
/// This mixin contains utility methods used across the MQTT event handling system.
mixin IsmChatMqttEventUtilitiesMixin {
  /// Checks if the sender is the current user.
  ///
  /// * `senderId`: The sender's user ID
  /// * [deviceId]: When set, only true for this physical device (same user **and**
  ///   same [projectConfig.deviceId]). Omit to match the logged-in user on **any**
  ///   device — use that for unread badges and push suppression on multi-device.
  bool isSenderMe(String? senderId, {String? deviceId}) {
    // This mixin only lives on the MQTT controller; reading it through
    // `this` avoids a GetX lookup that throws once logout deleted it.
    final controller = this as IsmChatMqttController;
    if (deviceId == null) {
      return senderId == controller.userConfig?.userId;
    }
    final isMyMessage = controller.userConfig?.userId == senderId &&
        deviceId == controller.projectConfig?.deviceId;
    return isMyMessage;
  }

  /// Whether to skip a Status-topic MQTT action that originated on this device.
  ///
  /// The same account on another phone must still apply the update (reactions,
  /// delete-for-all, delete-local). When [IsmChatMqttActionModel.deviceId] is
  /// absent, apply the update instead of treating it as a user-wide echo.
  bool shouldSkipSameDeviceMqttEcho(IsmChatMqttActionModel action) {
    final deviceId = action.deviceId?.trim() ?? '';
    if (deviceId.isEmpty) return false;
    return isSenderMe(action.userDetails?.userId, deviceId: deviceId);
  }

  /// Shows a push notification.
  ///
  /// * `title`: The title of the notification.
  /// * `body`: The body of the notification.
  /// * `data`: The notification data payload.
  void showPushNotification({
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) {
    if (IsmChatConfig.showNotification == null) return;
    IsmChatConfig.showNotification?.call(
      title,
      body,
      data,
    );
  }

  bool _unreadCountRunning = false;
  bool _unreadCountQueued = false;

  /// Handles unread messages for a specific user.
  ///
  /// One request at a time, plus one more if events arrived meanwhile. A burst
  /// used to send one request per event, and a late reply could bring back an
  /// older count.
  ///
  /// * `userId`: The user ID to check for unread messages.
  void handleUnreadMessages(String userId) async {
    if (isSenderMe(userId)) return;
    final controller = this as IsmChatMqttController;
    if (controller.isMqttDisposed) return;
    _unreadCountQueued = true;
    if (_unreadCountRunning) return;
    _unreadCountRunning = true;
    try {
      while (_unreadCountQueued && !controller.isMqttDisposed) {
        _unreadCountQueued = false;
        await controller.getChatConversationsUnreadCount();
      }
    } finally {
      _unreadCountRunning = false;
    }
  }
}

/// Whether the user turned push notifications off for [conversationId]. Local
/// alerts follow the same setting.
Future<bool> isConversationMuted(String conversationId) async {
  if (conversationId.isEmpty) return false;
  IsmChatConversationModel? conversation;
  if (IsmChatUtility.conversationControllerRegistered) {
    conversation =
        IsmChatUtility.conversationController.getConversation(conversationId);
  }
  conversation ??= await IsmChatConfig.dbWrapper?.getConversation(
    conversationId,
    scope: IsmChatMessageScope.none,
  );
  return conversation?.isPushNotificationEnabled == false;
}

/// Title of a local alert: the payload's [IsmChatMessageModel.notificationTitle]
/// (e.g. "Bob mentioned you in Ops"), else the group or sender name.
String resolveMessageNotificationTitle(IsmChatMessageModel message) {
  final notificationTitle = message.notificationTitle?.trim() ?? '';
  if (notificationTitle.isNotEmpty) return notificationTitle;

  // Prefer conversation title when present — MQTT may omit isGroup but still
  // send conversationTitle (e.g. group chats).
  final conversationTitle = _resolveGroupNotificationTitle(
    conversationId: message.conversationId,
    conversationTitle: message.conversationTitle,
    conversationDetails: message.conversationDetails,
  );
  if (conversationTitle.isNotEmpty) return conversationTitle;

  final senderDisplayName = message.senderInfo?.displayName.trim() ?? '';
  if (senderDisplayName.isNotEmpty &&
      senderDisplayName != (message.senderInfo?.userName ?? '').trim()) {
    return senderDisplayName;
  }

  final cachedConversation = message.conversationId != null &&
          message.conversationId!.isNotEmpty &&
          IsmChatUtility.conversationControllerRegistered
      ? IsmChatUtility.conversationController
          .getConversation(message.conversationId ?? '')
      : null;
  final cachedOpponentName =
      cachedConversation?.opponentDetails?.displayName.trim() ?? '';
  if (cachedOpponentName.isNotEmpty) return cachedOpponentName;

  return message.senderInfo?.userName ?? '';
}

String resolveCreateConversationNotificationTitle(
    IsmChatMqttActionModel actionModel) {
  final conversationTitle = _resolveGroupNotificationTitle(
    conversationId: actionModel.conversationId,
    conversationTitle: actionModel.conversationDetails?.conversationTitle,
  );
  if (conversationTitle.isNotEmpty) return conversationTitle;
  return actionModel.userDetails?.userName ?? '';
}

String _resolveGroupNotificationTitle({
  String? conversationId,
  String? conversationTitle,
  Map<String, dynamic>? conversationDetails,
}) {
  final fromMessage = conversationTitle?.trim();
  if (fromMessage != null && fromMessage.isNotEmpty) {
    return fromMessage;
  }
  final fromDetails =
      conversationDetails?['conversationTitle'] as String?;
  final detailsTitle = fromDetails?.trim();
  if (detailsTitle != null && detailsTitle.isNotEmpty) {
    return detailsTitle;
  }
  if (IsmChatUtility.conversationControllerRegistered) {
    final conversation = IsmChatUtility.conversationController
        .getConversation(conversationId ?? '');
    final fromCache = conversation?.conversationTitle?.trim();
    if (fromCache != null && fromCache.isNotEmpty) {
      return fromCache;
    }
  }
  return '';
}
