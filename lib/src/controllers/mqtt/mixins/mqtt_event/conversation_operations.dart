// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/utilities.dart';

/// Conversation operations mixin for IsmChatMqttEventMixin.
///
/// This mixin contains methods for handling conversation-related events.
mixin IsmChatMqttEventConversationOperationsMixin {
  /// Handles the creation of a new conversation event.
  ///
  /// The creator's other devices refresh their list too, without a
  /// notification. Only the device that created the conversation skips it.
  ///
  /// * `actionModel`: the creation of a new conversation event model to handle
  // ignore: unused_element
  // This method is called from event_processing.dart via mixin composition
  Future<void> handleCreateConversation(
      IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      if (utils.shouldSkipSameDeviceMqttEcho(actionModel)) return;
      if (!utils.isSenderMe(actionModel.userDetails?.userId)) {
        utils.showPushNotification(
          title: resolveCreateConversationNotificationTitle(actionModel),
          body: 'Conversation Created',
          data: actionModel.toMap(),
        );
      }
      if (IsmChatUtility.conversationControllerRegistered) {
        await IsmChatUtility.conversationController.getChatConversations();
      }
    }
  }

  /// Handles updates to conversation details (e.g. conversationDetailsUpdated).
  ///
  /// When the recipient is already on the chat screen, refresh from local DB
  /// first (block banner is Option A message rows) and fetch conversation
  /// details in the background so the banner is not blocked on the API round trip.
  ///
  /// * `actionModel`: The action model containing updated conversation details.
  void handleConversationUpdate(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      if (utils.isSenderMe(actionModel.userDetails?.userId)) return;
      final convId = actionModel.conversationId ?? '';
      if (IsmChatUtility.chatPageControllerRegistered &&
          convId.isNotEmpty &&
          IsmChatUtility.chatPageController.conversation?.conversationId ==
              convId) {
        final controller = IsmChatUtility.chatPageController;
        controller.isCoverationApiDetails = true;
        await IsmChatBlockUnblockCoordinator.refreshChatPageIfOpen(convId);
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (!IsmChatUtility.chatPageControllerRegistered) return;
          final c = IsmChatUtility.chatPageController;
          if (c.conversation?.conversationId != convId) return;
          c.update();
          if (IsmChatUtility.conversationControllerRegistered) {
            IsmChatUtility.conversationController.currentConversation =
                c.conversation;
            IsmChatUtility.conversationController.update();
          }
        });
        unawaited(controller.getConverstaionDetails().then((_) {
          if (!IsmChatUtility.chatPageControllerRegistered) return;
          final c = IsmChatUtility.chatPageController;
          if (c.conversation?.conversationId != convId) return;
          c.update();
        }));
        if (controller.messages.isNotEmpty) {
          unawaited(controller.getMessagesFromAPI(
            lastMessageTimestamp: controller.messages.last.sentAt,
          ));
        } else {
          unawaited(controller.getMessagesFromAPI());
        }
      }
      if (IsmChatUtility.conversationControllerRegistered) {
        await IsmChatUtility.conversationController.getChatConversations();
      }
    }
  }

  /// Clears local messages when `clearConversation` arrives on the Status topic.
  ///
  /// Clear-chat is per account: sync to other devices for the same user, skip
  /// only the originating device when [IsmChatMqttActionModel.deviceId] matches.
  void handleClearConversation(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      if (!utils.isSenderMe(actionModel.userDetails?.userId)) return;
      if (utils.shouldSkipSameDeviceMqttEcho(actionModel)) return;
      final conversationId = actionModel.conversationId?.trim() ?? '';
      if (conversationId.isEmpty) return;
      await IsmChatConfig.dbWrapper?.clearAllMessage(
        conversationId: conversationId,
      );
      if (IsmChatUtility.chatPageControllerRegistered) {
        final controller = IsmChatUtility.chatPageController;
        if (controller.conversation?.conversationId == conversationId) {
          controller.update();
        }
      }
      if (IsmChatUtility.conversationControllerRegistered) {
        // Same refresh path as [IsmChatPageViewModel.clearAllMessages] on this
        // device so list order and subtitles match after a remote clear.
        await IsmChatUtility.conversationController.getChatConversations();
      }
    }
  }

  /// Applies `conversationPinned` / `conversationUnpinned`.
  ///
  /// Pins are per user, so this only follows the signed-in user's own devices.
  /// This device's own event is applied too: repeating it is harmless, and it
  /// carries the server's pin time.
  void handleConversationPin(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      if (!utils.isSenderMe(actionModel.userDetails?.userId)) return;
      await IsmChatConversationPinCoordinator.applyChange(
        conversationId: actionModel.conversationId?.trim() ?? '',
        isPinned: actionModel.action == IsmChatActionEvents.conversationPinned,
        pinnedAt: actionModel.sentAt > 0 ? actionModel.sentAt : null,
      );
    }
  }

  /// Handles deletion of chat from local storage.
  ///
  /// * `actionModel`: The action model containing details for deletion.
  void handleDeletChatFromLocal(IsmChatMqttActionModel actionModel) async {
    if (IsmChatProperties.chatPageProperties.isAllowedDeleteChatFromLocal) {
      final controller = Get.find<IsmChatMqttController>();
      final deleteChat = await controller.deleteChatFormDB('',
          conversationId: actionModel.conversationId ?? '');

      if (deleteChat && IsmChatUtility.conversationControllerRegistered) {
        await IsmChatUtility.conversationController.getChatConversations();
      }
    }
  }
}
