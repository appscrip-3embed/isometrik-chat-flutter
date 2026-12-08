// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
import 'dart:async';
import 'dart:collection';

import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/keyed_task_queue.dart';

/// Variables mixin for IsmChatMqttEventMixin.
///
/// This mixin contains all state variables, queues, controllers, and observable variables
/// used by the MQTT event mixin. All variables are directly accessible by other mixins
/// since they're all part of the same mixin composition.
mixin IsmChatMqttEventVariablesMixin {
  // Note: _controller getter removed as it's not used in the current implementation.
  // If needed in the future, it can be accessed via Get.find<IsmChatMqttController>() directly.

  /// Queue for storing incoming chat messages that need to be processed.
  final Queue<IsmChatMessageModel> eventQueue = Queue();

  /// Delivered and read requests, in order per conversation.
  ///
  /// Separate from [eventQueue], so a slow request never delays a message.
  final messageAcks = IsmChatKeyedTaskQueue();

  /// Flag indicating whether event processing is currently in progress.
  var isEventProcessing = false;

  /// Stores the ID of the last processed message to prevent duplicates.
  String messageId = '';

  /// List of actions related to message delivery status.
  List<IsmChatMqttActionModel> deliverdActions = [];

  /// List of actions related to message read status.
  List<IsmChatMqttActionModel> readActions = [];

  /// Debouncer for delivery status MQTT actions.
  final ismChatDeliveredDebounce = IsmChatActionDebounce();

  /// Debouncer for read status MQTT actions (separate so delivery cannot cancel read).
  final ismChatReadDebounce = IsmChatActionDebounce();

  /// Stream controller for broadcasting MQTT events.
  var eventStreamController = StreamController<EventModel>.broadcast();

  /// List of event listener callbacks.
  var eventListeners = <Function(EventModel)>[];

  /// Subscription per listener added through `IsmChat.i.addEventListener`,
  /// so `removeEventListener` can cancel exactly that one.
  final Map<Function(EventModel), StreamSubscription<EventModel>>
      eventListenerSubscriptions = {};

  /// Observable list of users currently typing.
  final RxList<IsmChatTypingModel> _typingUsers = <IsmChatTypingModel>[].obs;
  List<IsmChatTypingModel> get typingUsers => _typingUsers;
  set typingUsers(List<IsmChatTypingModel> value) => _typingUsers.value = value;

  /// Hides each typist once their typing events stop; every new event from
  /// them restarts their timer.
  final Map<IsmChatTypingModel, Timer> typingExpiryTimers = {};

  /// Stops showing [userName] as typing in [conversationId], e.g. because
  /// their message just arrived.
  void stopTyping(String conversationId, String userName) {
    final user = IsmChatTypingModel(
      conversationId: conversationId,
      userName: userName,
    );
    typingExpiryTimers.remove(user)?.cancel();
    typingUsers.remove(user);
  }

  /// Observable flag indicating if the app is in background.
  final RxBool _isAppBackground = false.obs;
  bool get isAppInBackground => _isAppBackground.value;
  set isAppInBackground(bool value) => _isAppBackground.value = value;

  /// Stores messages pending to be processed.
  IsmChatConversationModel? chatPendingMessages;

  /// Recently handled MQTT actions (bounded), see [markActionHandled].
  final LinkedHashSet<String> _handledActionKeys = LinkedHashSet<String>();

  /// True the first time [action] is seen; false for a duplicate delivery.
  ///
  /// Actions used to share the chat-message dedupe slot keyed only by
  /// `sentAt`, so two different actions with the same timestamp (e.g. two
  /// admins added in one operation) dropped the second one.
  bool markActionHandled(IsmChatMqttActionModel action) {
    final members =
        action.members?.map((m) => m.userId).join(',') ?? '';
    final key = [
      action.action.name,
      action.sentAt,
      action.conversationId ?? '',
      action.messageId ?? '',
      action.memberId ?? '',
      action.meetingId ?? '',
      members,
    ].join('|');
    if (!_handledActionKeys.add(key)) return false;
    if (_handledActionKeys.length > 256) {
      _handledActionKeys.remove(_handledActionKeys.first);
    }
    return true;
  }

  /// Last conversation-details refresh triggered by a typing event, per
  /// conversation (see typing_events.dart).
  final Map<String, DateTime> typingDetailsRefreshedAt = {};

  /// Set when the MQTT controller closes (logout). Event handlers that are
  /// still awaiting DB or API work check it and stop instead of touching
  /// controllers that are gone.
  bool isMqttDisposed = false;

  /// Cancels pending debounced receipt work so it cannot run after logout.
  void cancelMqttEventTimers() {
    ismChatDeliveredDebounce.cancel();
    ismChatReadDebounce.cancel();
    for (final timer in typingExpiryTimers.values) {
      timer.cancel();
    }
    typingExpiryTimers.clear();
    eventQueue.clear();
    messageAcks.clear();
    deliverdActions.clear();
    readActions.clear();
  }
}
