// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
import 'dart:async';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/utilities.dart';

/// Observer operations mixin for IsmChatMqttEventMixin.
///
/// This mixin contains methods for handling observer join and leave events.
mixin IsmChatMqttEventObserverOperationsMixin {
  /// Handles an observer join and leave event.
  ///
  /// * `actionModel`: The observer join and leave event model to handle
  void handleObserverJoinAndLeave(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      if (utils.isSenderMe(actionModel.senderId)) return;
      final conversationId = actionModel.conversationId ?? '';
      final hasConversation =
          await IsmChatConfig.dbWrapper?.hasConversation(conversationId) ??
              false;
      if (hasConversation) {
        final message = IsmChatMessageModel(
          body: '',
          userName: actionModel.userDetails?.userName ?? '',
          customType: actionModel.customType,
          sentAt: actionModel.sentAt,
          sentByMe: false,
          senderInfo: UserDetails(
            userProfileImageUrl: actionModel.userDetails?.profileImageUrl ?? '',
            userName: actionModel.userDetails?.userName ?? '',
            userIdentifier: actionModel.userDetails?.userIdentifier ?? '',
            userId: actionModel.userDetails?.userId ?? '',
            online: true,
            lastSeen: 0,
          ),
          metaData: IsmChatMetaData(messageSentAt: actionModel.sentAt),
        );

        await IsmChatConfig.dbWrapper?.updateConversation(
          conversationId: conversationId,
          update: (conversation) => conversation?.copyWith(
            messages: Map<String, IsmChatMessageModel>.from(
              conversation.messages ?? const {},
            )..[message.key] = message,
          ),
        );
        if (IsmChatUtility.chatPageControllerRegistered) {
          final chatController = IsmChatUtility.chatPageController;
          if (chatController.conversation?.conversationId ==
              message.conversationId) {
            await chatController
                .getMessagesFromDB(actionModel.conversationId ?? '');
          }
        }
        if (IsmChatUtility.conversationControllerRegistered) {
          unawaited(
              IsmChatUtility.conversationController.getConversationsFromDB());
        }
      }
    }
  }
}
