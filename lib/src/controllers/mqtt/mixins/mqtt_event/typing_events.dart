// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
import 'dart:async';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/utilities.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/variables.dart';

/// Typing events mixin for IsmChatMqttEventMixin.
///
/// This mixin contains methods for handling typing indicator events.
/// Minimum gap between conversation-details refreshes triggered by typing.
const Duration _typingDetailsRefreshInterval = Duration(seconds: 30);

/// How long a typist stays shown after their latest typing event. Longer
/// than the sender's resend interval (3 s, see `notifyTyping`) plus network
/// jitter, so continuous typing shows continuously.
const Duration _typingVisibleFor = Duration(seconds: 4);

mixin IsmChatMqttEventTypingEventsMixin {
  /// Handles a typing event.
  ///
  /// * `actionModel`: The typing event model to handle
  // ignore: unused_element
  // This method is called from event_processing.dart via mixin composition
  void handleTypingEvent(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin &&
        self is IsmChatMqttEventVariablesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      if (utils.isSenderMe(actionModel.userDetails?.userId)) return;
//this is to update user status when they are typing(if lastTimestamp logic is removed , remove this code too)
      // Call conversation details API when typing event is received to refresh online status
      if (IsmChatUtility.chatPageControllerRegistered) {
        final controller = IsmChatUtility.chatPageController;
        final conversationId = actionModel.conversationId ?? '';
        if (controller.conversation?.conversationId == conversationId) {
          // Refresh the opponent's online status, at most once per interval:
          // typing events arrive every couple of seconds while someone types.
          final vars = self as IsmChatMqttEventVariablesMixin;
          final now = DateTime.now();
          final last = vars.typingDetailsRefreshedAt[conversationId];
          if (last == null ||
              now.difference(last) >= _typingDetailsRefreshInterval) {
            vars.typingDetailsRefreshedAt[conversationId] = now;
            unawaited(controller.getConverstaionDetails());
          }
        }
      }

      final user = IsmChatTypingModel(
        conversationId: actionModel.conversationId ?? '',
        userName: actionModel.userDetails?.userName ?? '',
      );
      // One entry per typist, kept while their events keep coming. Each event
      // used to add a copy shown for a fixed 2 s, while senders notify only
      // every few seconds, so the indicator flickered during typing.
      final state = self as IsmChatMqttEventVariablesMixin;
      state.typingExpiryTimers.remove(user)?.cancel();
      if (!state.typingUsers.contains(user)) state.typingUsers.add(user);
      state.typingExpiryTimers[user] = Timer(_typingVisibleFor, () {
        state.typingExpiryTimers.remove(user);
        state.typingUsers.remove(user);
      });
    }
  }
}
