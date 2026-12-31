// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
import 'dart:async';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/utilities.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/variables.dart';
import 'package:isometrik_chat_flutter/src/utilities/history_sync_tracker.dart';
import 'package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart';

/// Message handlers mixin for IsmChatMqttEventMixin.
///
/// This mixin contains methods for handling incoming messages and local notifications.
mixin IsmChatMqttEventMessageHandlersMixin {
  /// Handles a message.
  ///
  /// * `message`: The message to handle
  // ignore: unused_element
  // This method is called from event_processing.dart via mixin composition
  Future<void> handleMessage(IsmChatMessageModel message) async {
    _trackCallMeetingLiveness(message);
    final self = this;
    var isFromThisDevice = false;
    var isFromCurrentUser = false;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      final senderId = message.senderInfo?.userId;
      isFromThisDevice =
          utils.isSenderMe(senderId, deviceId: message.deviceId);
      isFromCurrentUser = utils.isSenderMe(senderId);
      // Allow own call bubbles through so the initiator sees "In call" at start.
      if (isFromThisDevice && !message.isSdkCallBubbleMessage) {
        return;
      }
      if (!isFromCurrentUser) {
        utils.handleUnreadMessages(message.senderInfo?.userId ?? '');
      }
    }
    if (self is IsmChatMqttEventVariablesMixin) {
      // Their message is here: stop showing them as typing (WhatsApp).
      (self as IsmChatMqttEventVariablesMixin).stopTyping(
        message.conversationId ?? '',
        message.senderInfo?.userName ?? '',
      );
    }
    // No early return when the SDK chat list is not mounted: host apps with
    // their own list still need the message stored and the delivered ack
    // sent. Every list-controller use below checks registration itself.
    // Details only: the chat's message history is not needed here, and
    // decoding it for every incoming message cost O(history) per message.
    var conversation = await IsmChatConfig.dbWrapper?.getConversation(
      message.conversationId ?? '',
      scope: IsmChatMessageScope.none,
    );
    final hideMemberLeave =
        !message.isVisibleInGroupChat(conversation);
    // Slack-style threads: a reply that lives only in a thread must not land
    // in the channel list. It goes to the open thread panel (if any) and only
    // moves the root's "N replies" badge. Always false with threads off.
    final isThreadOnlyReply =
        IsmChatThreadCoordinator.shouldHideFromTimeline(message);
    // Any thread reply (thread-only or "also sent to channel") moves the
    // root's "N replies" badge.
    final isIncomingThreadReply = IsmChatThreadCoordinator.isEnabled &&
        IsmChatThreadCoordinator.isThreadReply(message);
    // True when a thread panel is open on this thread and already moved the
    // root's badge on the channel row — bumping it again would double-count.
    final deliveredToOpenThread = isIncomingThreadReply &&
        IsmChatThreadController.deliverIncomingReply(message);
    // Set once the open chat shows this message from memory (see the reload
    // below): how many database reads had replaced its list at that point.
    int? replacedFromDbWhenShown;
    if (conversation != null && IsmChatUtility.chatPageControllerRegistered) {
      final controller = IsmChatUtility.chatPageController;
      if (message.conversationId == controller.conversation?.conversationId &&
          !hideMemberLeave) {
        replacedFromDbWhenShown = controller.messagesReplacedFromDb;
        if (isThreadOnlyReply) {
          // Badge only — the reply itself stays out of the channel list.
          if (!deliveredToOpenThread) {
            controller.messages =
                IsmChatThreadCoordinator.applyReplyToRootInList(
              List<IsmChatMessageModel>.from(controller.messages),
              message,
            );
          }
          controller.update();
        } else {
          final incomingId = message.messageId?.trim() ?? '';
          // Already on screen, e.g. fetched by the reconnect catch-up while
          // this copy was in flight: keep the shown row (it may already
          // carry receipts) instead of adding the message twice.
          final alreadyShown = incomingId.isNotEmpty &&
              controller.messages.any((m) => m.messageId == incomingId);
          // Built aside and assigned once: the list rebuilds a single time.
          var next = List<IsmChatMessageModel>.from(controller.messages);
          if (!alreadyShown) next.add(message);
          // Same rules as [getMessagesFromDB]: merge call events into one bubble.
          next = controller.commonController.sortMessages(
            controller.filterMessages(next),
          );
          // Also-sent thread reply: bump the root's badge on the channel row.
          if (isIncomingThreadReply && !deliveredToOpenThread) {
            next = IsmChatThreadCoordinator.applyReplyToRootInList(
              next,
              message,
            );
          }
          controller
            ..messages = next
            ..update();
        }
      }
    }
    // Newly added to a group: row may be missing locally while MQTT still delivers
    // messages and local notifications. Bootstrap from the payload so the list
    // updates immediately; back-fill full metadata from the server.
    if (conversation == null) {
      final bootstrapped =
          IsmChatGroupSystemMessageCoordinator
              .bootstrapConversationFromIncomingMessage(
        message,
        sentByMe: isFromCurrentUser,
      );
      if (bootstrapped != null) {
        // Seed only if still missing: another handler may have created the
        // row while this one was reading.
        final stored = await IsmChatConfig.dbWrapper?.updateConversation(
          conversationId: bootstrapped.conversationId ?? '',
          scope: IsmChatMessageScope.none,
          update: (latest) => latest == null ? bootstrapped : null,
        );
        conversation = stored ??
            await IsmChatConfig.dbWrapper?.getConversation(
              bootstrapped.conversationId ?? '',
              scope: IsmChatMessageScope.none,
            ) ??
            bootstrapped;
        IsmChatGroupSystemMessageCoordinator.syncConversationListCache(
          conversation,
        );
      }
      if (IsmChatUtility.conversationControllerRegistered) {
        unawaited(
          IsmChatUtility.conversationController.getChatConversations(),
        );
      }
      if (conversation == null) {
        return;
      }
    }
    if (!isFromThisDevice &&
        conversation.lastMessageDetails?.messageId == message.messageId) {
      return;
    }

    // Never apply an incoming message to the wrong group when multiple groups
    // share the same members/name but have different conversationIds.
    if (conversation.conversationId != message.conversationId) return;

    final conversationId = message.conversationId ?? '';
    if (conversationId.isEmpty ||
        conversation.conversationId != conversationId) {
      return;
    }
    // Invalidate a DB reload that already started so it cannot paint a list
    // that is missing this row. The queued save bumps the counter again.
    if (IsmChatUtility.chatPageControllerRegistered &&
        IsmChatUtility.chatPageController.conversation?.conversationId ==
            conversationId) {
      IsmChatUtility.chatPageController.bumpMessagesGeneration();
    }
    // The chat open beside the list (web) has nothing unread, unless a message
    // in it was marked unread.
    int unreadAfter(IsmChatConversationModel row) {
      final isOpenBesideList = IsmChatResponsive.isWeb(
            IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
          ) &&
          _isChatOpen(conversationId) &&
          !IsmChatMarkUnreadCoordinator.isReadPaused(conversationId);
      return isOpenBesideList ? 0 : (row.unreadMessagesCount ?? 0) + 1;
    }

    // Unread count and preview, for both the row on screen and the stored one.
    IsmChatConversationModel withIncoming(IsmChatConversationModel row) {
      if (hideMemberLeave) return row;
      // Thread-only replies still bump the unread badge (product decision,
      // matching the backend) but never replace the conversation preview.
      if (isThreadOnlyReply) {
        return isFromCurrentUser
            ? row
            : row.copyWith(unreadMessagesCount: unreadAfter(row));
      }
      final alreadyApplied = !isFromThisDevice &&
          row.lastMessageDetails?.messageId == message.messageId;
      if (alreadyApplied) return row;
      return row.copyWith(
        unreadMessagesCount:
            isFromCurrentUser ? row.unreadMessagesCount : unreadAfter(row),
        lastMessageDetails: row.lastMessageDetails?.copyWith(
          sentByMe: message.sentByMe,
          senderId: message.senderInfo?.userId ?? '',
          showInConversation: true,
          sentAt: message.sentAt,
          senderName: message.senderInfo?.userName,
          messageType: message.messageType?.value ?? 0,
          messageId: message.messageId ?? '',
          conversationId: conversationId,
          body: message.body,
          mentionedUsers: message.mentionedUsers ?? const [],
          customType: message.customType,
          action: message.action ?? '',
          meetingId: message.meetingId,
          meetingType: message.meetingType,
          callDurations: message.callDurations,
          deliverCount: 0,
          deliveredTo: [],
          readCount: 0,
          readBy: [],
          reactionType: '',
        ),
      );
    }

    // Persist against the latest stored copy. Delivery and read receipts
    // edit this same conversation and must not overwrite this insert. Only
    // the rows save() reads are loaded: the message's own keys, its thread
    // root and the other bubbles of its call (see IsmChatMessageScope).
    final saveScope = IsmChatMessageScope.forMessage(message);
    IsmChatConversationModel? save(IsmChatConversationModel? latest) {
      if (latest == null || latest.conversationId != conversationId) {
        return null;
      }
      final next = withIncoming(latest);
      var messages = Map<String, IsmChatMessageModel>.from(
        next.messages ?? {},
      );
      // Persist the root's new replyCount. A thread-only reply changes
      // nothing else on disk.
      if (isIncomingThreadReply || (isThreadOnlyReply && !hideMemberLeave)) {
        messages =
            IsmChatThreadCoordinator.applyReplyToRootInMap(messages, message);
      }
      if (isThreadOnlyReply && !hideMemberLeave) {
        return next.copyWith(messages: messages);
      }
      return next.copyWith(
        messages: IsmChatDBWrapper.mergeCallMessageIntoMap(messages, message),
      );
    }

    // Host apps with their own chat list have no row to update.
    if (IsmChatUtility.conversationControllerRegistered) {
      await IsmChatUtility.conversationController.updateConversationRow(
        conversationId: conversationId,
        show: withIncoming,
        save: save,
        scope: saveScope,
      );
    } else {
      await IsmChatConfig.dbWrapper?.updateConversation(
        conversationId: conversationId,
        scope: saveScope,
        update: save,
      );
    }
    // Moves the chat's synced-through mark only while the connection has
    // stayed up since the chat last synced; after a drop this message may
    // sit above messages that never arrived (see IsmChatHistorySyncTracker).
    final syncedThrough = IsmChatHistorySyncTracker.recordLiveMessage(
      conversationId,
      message.sentAt,
    );
    if (syncedThrough != null) {
      unawaited(
        IsmChatConfig.dbWrapper?.saveSyncedThrough(
              conversationId,
              syncedThrough,
            ) ??
            Future<void>.value(),
      );
    }
    final mqtt = this as IsmChatMqttController;
    if (mqtt.isMqttDisposed) return;
    if (IsmChatUtility.conversationControllerRegistered) {
      final list = IsmChatUtility.conversationController;
      // updateConversationRow already changed and re-sorted a row on screen.
      // A reload decodes every stored message of every chat, and it ran for
      // each incoming message; keep it for chats not listed yet.
      if (list.getConversation(conversationId) == null) {
        unawaited(list.getConversationsFromDB());
      }
    }
    if (_isChatOpen(conversationId)) {
      final page = IsmChatUtility.chatPageController;
      // The message is already on screen. A full reload re-read the whole
      // chat from disk for every incoming message; it is still needed for
      // this device's own echo (it replaces the unsent copy) and when a
      // database read replaced the list after the message was shown.
      if (isFromThisDevice ||
          replacedFromDbWhenShown == null ||
          page.messagesReplacedFromDb != replacedFromDbWhenShown) {
        page.scheduleMessagesReload(conversationId);
      }
    }
    if (isFromThisDevice) return;
    // Opponent replied / messaged — refresh our sent-message ticks from server
    // in case the read MQTT event was dropped (e.g. shared debouncer race).
    if (_isChatOpen(conversationId)) {
      IsmChatUtility.chatPageController.requestMessageStatusSync();
    }
    // Not awaited: the next message must not wait for these requests.
    mqtt.messageAcks.add(
      conversationId,
      () => _acknowledge(mqtt, conversationId, message.messageId ?? ''),
    );
  }

  bool _isChatOpen(String conversationId) =>
      IsmChatUtility.chatPageControllerRegistered &&
      IsmChatUtility.chatPageController.conversation?.conversationId ==
          conversationId;

  /// Reports a message as delivered, then as read when its chat is open.
  Future<void> _acknowledge(
    IsmChatMqttController mqtt,
    String conversationId,
    String messageId,
  ) async {
    // Requests use the signed-in user's token, so stop after a logout.
    if (mqtt.isMqttDisposed) return;
    await mqtt.pingMessageDelivered(
      conversationId: conversationId,
      messageId: messageId,
    );
    if (!_isChatOpen(conversationId)) return;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (mqtt.isAppInBackground || mqtt.isMqttDisposed) return;
    await mqtt.readSingleMessage(
      conversationId: conversationId,
      messageId: messageId,
    );
  }

  /// Handles a local notification.
  ///
  /// * `message`: The message to handle
  Future<void> handleLocalNotification(IsmChatMessageModel message) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      // Any device logged into this user — do not show local/foreground banners.
      if (utils.isSenderMe(message.senderInfo?.userId)) {
        return;
      }
    }
    if (message.events != null &&
        message.events?.sendPushNotification == false) {
      return;
    }

    // Skip local alerts when this conversation has push notifications muted.
    final conversationId = message.conversationId ?? '';
    if (await isConversationMuted(conversationId)) return;

    final notificationTitle = resolveMessageNotificationTitle(message);
    final notificationBody = resolveMessageNotificationBody(message);
    if (IsmChatResponsive.isMobile(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context)) {
      if (self is IsmChatMqttEventVariablesMixin) {
        final vars = self as IsmChatMqttEventVariablesMixin;
        if (vars.isAppInBackground) {
          final notificationData = message.toMap();
          // Ensure conversationId is always included in notification payload
          // even if it was null and removed by removeNullValues()
          if (!notificationData.containsKey('conversationId') ||
              notificationData['conversationId'] == null) {
            notificationData['conversationId'] = message.conversationId ?? '';
          }
          if (self is IsmChatMqttEventUtilitiesMixin) {
            (self as IsmChatMqttEventUtilitiesMixin).showPushNotification(
                title: notificationTitle,
                body: notificationBody,
                data: notificationData);
          }
          return;
        }
      }
    }
    if (IsmChatUtility.chatPageControllerRegistered) {
      if (IsmChatUtility.chatPageController.conversation?.conversationId ==
          message.conversationId) {
        return;
      }
    }
    try {
      final notificationData = message.toMap();
      // Ensure conversationId is always included in notification payload
      // even if it was null and removed by removeNullValues()
      if (!notificationData.containsKey('conversationId') ||
          notificationData['conversationId'] == null) {
        notificationData['conversationId'] = message.conversationId ?? '';
      }
      if (self is IsmChatMqttEventUtilitiesMixin) {
        (self as IsmChatMqttEventUtilitiesMixin).showPushNotification(
            title: notificationTitle,
            body: notificationBody,
            data: notificationData);
      }
    } catch (e, st) {
      IsmChatLog.error('Local notification failed: $e', st);
      IsmChatSdkEvents.internal(
        'notification_display_failed',
        isError: true,
        error: e,
        stackTrace: st,
        conversationId: message.conversationId,
        messageId: message.messageId,
      );
    }
  }
}

/// Body of a local alert: the payload's [IsmChatMessageModel.notificationBody],
/// else the message text. An encrypted message is decrypted first, because its
/// notification body is cipher text.
String resolveMessageNotificationBody(IsmChatMessageModel message) {
  if (message.encrypted == true) {
    return IsmChatUtility.truncateNotificationBody(
      _decryptedNotificationBody(message),
    );
  }
  final notification = message.notificationBody?.trim() ?? '';
  if (notification.isNotEmpty) return notification;

  final content = message.body.trim();
  // Web PDF sends store the file name in body. Alerts should say "Document".
  if (_isDocumentAlert(message)) {
    return IsmChatUtility.resolveDocumentNotificationBody(
      body: content,
      attachmentName: message.attachments?.firstOrNull?.name,
    );
  }
  return content;
}

bool _isDocumentAlert(IsmChatMessageModel message) {
  if (message.customType == IsmChatCustomMessageType.file) return true;
  final attachment = message.attachments?.firstOrNull;
  if (attachment == null) return false;
  final mime = (attachment.mimeType ?? '').toLowerCase();
  final extension = (attachment.extension ?? '').toLowerCase();
  final name = (attachment.name ?? '').toLowerCase();
  return mime.contains('pdf') || extension == 'pdf' || name.endsWith('.pdf');
}

String _decryptedNotificationBody(IsmChatMessageModel message) {
  if (message.body.isNotEmpty) return message.body;

  final encryptedText = message.notificationBody ?? '';
  if (encryptedText.isEmpty) return '';

  final metaData = message.metaData;
  final isBroadcast = metaData?.isBroadCastMessage == true;
  final groupcastId = metaData?.groupCastId ?? '';
  final decryptionId = isBroadcast && groupcastId.isNotEmpty
      ? groupcastId
      : message.conversationId ?? '';
  return IsmChatUtility.decryptMessage(encryptedText, decryptionId);
}

/// MQTT / new chat rows only — never call from history/API load.
void _trackCallMeetingLiveness(IsmChatMessageModel message) {
  if (!message.isSdkCallBubbleMessage) return;
  final action = (message.action ?? '').trim();
  if (action.startsWith('meetingEnded')) {
    final custom = message.metaData?.customMetaData ?? const <String, dynamic>{};
    var membersCount = int.tryParse(custom['membersCount']?.toString() ?? '');
    final fromMessage = message.membersCount;
    if (membersCount == null && fromMessage != null && fromMessage > 0) {
      membersCount = fromMessage;
    }
    final spuriousGroupEnd =
        (action == 'meetingEndedDueToNoUserPublishing' ||
                action == 'meetingEndedDueToRejectionByAll') &&
            membersCount != null &&
            membersCount > 0;
    if (!spuriousGroupEnd) {
      IsmChatCallMeetingLiveness.markEnded(message.meetingId);
    }
    return;
  }
  if (action == IsmChatActionEvents.memberJoin.name) {
    IsmChatCallMeetingLiveness.markConnected(message.meetingId);
    return;
  }
  if (action == IsmChatActionEvents.meetingCreated.name) {
    IsmChatCallMeetingLiveness.markLive(message.meetingId);
  }
  if (action == IsmChatActionEvents.memberLeave.name) {
    IsmChatCallMeetingLiveness.markOngoing(message.meetingId);
  }
}
