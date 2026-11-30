// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/utilities.dart';

/// Reactions mixin for IsmChatMqttEventMixin.
///
/// This mixin contains methods for handling message reaction events.
mixin IsmChatMqttEventReactionsMixin
     {
  /// Handles an add and remove reaction event.
  ///
  /// * `actionModel`: The add and remove reaction event model to handle
  void handleAddAndRemoveReaction(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      if (utils.shouldSkipSameDeviceMqttEcho(actionModel)) return;
      final actorUserId = actionModel.userDetails?.userId ?? '';
      final conversationId = actionModel.conversationId ?? '';
      var hasStoredMessages = false;
      IsmChatMessageModel? changed;
      // Find and edit the row inside the per-conversation write queue: a
      // read-then-save here could overwrite a message inserted meanwhile.
      await IsmChatConfig.dbWrapper?.updateConversation(
        conversationId: conversationId,
        update: (conversation) {
          final allMessages = conversation?.messages;
          if (conversation == null || allMessages == null) return null;
          hasStoredMessages = true;
          MapEntry<String, IsmChatMessageModel>? message;
          for (final entry in allMessages.entries) {
            if (entry.value.messageId == actionModel.messageId) {
              message = entry;
              break;
            }
          }
          if (message == null) return null;
          _applyReaction(message.value, actionModel, actorUserId);
          final messages = Map<String, IsmChatMessageModel>.from(allMessages)
            ..[message.key] = message.value;
          changed = message.value;
          return conversation.copyWith(messages: messages);
        },
      );
      if (!hasStoredMessages) return;
      final changedMessage = changed;
      if (changedMessage == null) {
        IsmChatThreadController.deliverReactionChange(
          messageId: actionModel.messageId ?? '',
          emojiKey: actionModel.reactionType ?? '',
          added: actionModel.action == IsmChatActionEvents.reactionAdd,
          userId: actionModel.userDetails?.userId,
        );
        if (IsmChatUtility.chatPageControllerRegistered) {
          final controller = IsmChatUtility.chatPageController;
          if (controller.conversation?.conversationId == conversationId) {
            await controller.getMessagesFromDB(conversationId);
          }
        }
        if (IsmChatUtility.conversationControllerRegistered) {
          await IsmChatUtility.conversationController.getChatConversations();
        }
        return;
      }
      IsmChatThreadController.deliverMessageUpdate(changedMessage);
      if (IsmChatUtility.chatPageControllerRegistered) {
        final controller = IsmChatUtility.chatPageController;
        if (controller.conversation?.conversationId == conversationId) {
          await controller.getMessagesFromDB(conversationId);
        }
      }
      if (IsmChatUtility.conversationControllerRegistered) {
        await IsmChatUtility.conversationController.getChatConversations();
      }
    }
  }

  /// Adds or removes [actorUserId]'s reaction on [message] in place.
  ///
  /// Uses MessageReactionModel.addUserIfAbsent / removeUser so API success
  /// and MQTT echo never double-list the same reactor on the sender device.
  void _applyReaction(
    IsmChatMessageModel message,
    IsmChatMqttActionModel actionModel,
    String actorUserId,
  ) {
    var isEmoji = false;
    if (actionModel.action == IsmChatActionEvents.reactionAdd) {
      for (var x in message.reactions ?? <MessageReactionModel>[]) {
        if (x.emojiKey == actionModel.reactionType) {
          x.addUserIfAbsent(actorUserId);
          isEmoji = true;
          break;
        }
      }
      if (isEmoji == false) {
        message.reactions ??= [];
        message.reactions?.add(
          MessageReactionModel(
            emojiKey: actionModel.reactionType ?? '',
            userIds: [actorUserId],
          ),
        );
      }
    } else {
      for (var x in message.reactions ?? <MessageReactionModel>[]) {
        if (x.emojiKey == actionModel.reactionType && x.userIds.length > 1) {
          x.removeUser(actorUserId);
          isEmoji = true;
        }
      }
      if (isEmoji == false) {
        message.reactions ??= [];
        message.reactions
            ?.removeWhere((e) => e.emojiKey == actionModel.reactionType);
      }
    }
  }
}

