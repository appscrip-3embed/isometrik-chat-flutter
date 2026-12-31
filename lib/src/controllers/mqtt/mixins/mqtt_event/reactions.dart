// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/utilities.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/variables.dart';
import 'package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart';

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

  /// Shows a local alert when someone reacts to the signed-in user's message.
  ///
  /// Skipped like a message alert: own reaction, muted chat, or chat already
  /// open. [payload] is passed on as the alert's data.
  Future<void> handleReactionNotification(
    IsmChatMqttActionModel actionModel,
    Map<String, dynamic> payload,
  ) async {
    final self = this;
    if (actionModel.action != IsmChatActionEvents.reactionAdd ||
        IsmChatConfig.showNotification == null ||
        self is! IsmChatMqttEventUtilitiesMixin ||
        self is! IsmChatMqttEventVariablesMixin) {
      return;
    }
    final utils = self as IsmChatMqttEventUtilitiesMixin;
    final vars = self as IsmChatMqttEventVariablesMixin;
    final conversationId = actionModel.conversationId ?? '';
    final reactorId = actionModel.userDetails?.userId ?? '';
    if (conversationId.isEmpty ||
        reactorId.isEmpty ||
        utils.isSenderMe(reactorId)) {
      return;
    }
    // MQTT can deliver the same event again after a reconnect.
    if (!vars.markActionHandled(actionModel)) return;
    try {
      if (!await _isReactionToMe(utils, actionModel, payload)) return;
      if (await isConversationMuted(conversationId)) return;
      if (vars.isMqttDisposed) return;
      final isChatOpen = IsmChatUtility.chatPageControllerRegistered &&
          IsmChatUtility.chatPageController.conversation?.conversationId ==
              conversationId;
      if (isChatOpen && !vars.isAppInBackground) return;
      utils.showPushNotification(
        title: resolveReactionNotificationTitle(actionModel, payload),
        body: resolveReactionNotificationBody(actionModel),
        data: Map<String, dynamic>.of(payload),
      );
    } catch (e, st) {
      IsmChatLog.error('Reaction notification failed: $e', st);
      IsmChatSdkEvents.internal(
        'notification_display_failed',
        isError: true,
        error: e,
        stackTrace: st,
        conversationId: conversationId,
        messageId: actionModel.messageId,
      );
    }
  }

  /// Whether the signed-in user wrote the message that got the reaction.
  ///
  /// The stored message says so directly. Without it, `receiverIdentifier`
  /// (the author) is compared with this user's identifier.
  Future<bool> _isReactionToMe(
    IsmChatMqttEventUtilitiesMixin utils,
    IsmChatMqttActionModel actionModel,
    Map<String, dynamic> payload,
  ) async {
    final conversation = await IsmChatConfig.dbWrapper
        ?.getConversation(actionModel.conversationId ?? '');
    for (final message in conversation?.messages?.values ??
        const <IsmChatMessageModel>[]) {
      if (message.messageId != actionModel.messageId) continue;
      final authorId = message.senderInfo?.userId ?? '';
      if (authorId.isNotEmpty) return utils.isSenderMe(authorId);
      break;
    }

    final receiver = payload['receiverIdentifier']?.toString().trim() ?? '';
    if (receiver.isEmpty) return false;
    var mine = '';
    if (IsmChatUtility.conversationControllerRegistered) {
      mine = IsmChatUtility
              .conversationController.userDetails?.userIdentifier
              .trim() ??
          '';
    }
    if (mine.isEmpty) {
      final user = await IsmChatConversationsRepository().getUserData();
      mine = user?.userIdentifier.trim() ?? '';
    }
    return receiver == mine;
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

/// "👍 Bob reacted". A reaction key this SDK does not know is left out.
String resolveReactionNotificationTitle(
  IsmChatMqttActionModel actionModel,
  Map<String, dynamic> payload,
) {
  final sent = payload['emoji']?.toString().trim() ?? '';
  final emoji = sent.isNotEmpty
      ? sent
      : IsmChatEmoji.tryFromValue(actionModel.reactionType)?.emoji ?? '';
  final name = actionModel.userDetails?.userName.trim() ?? '';
  final title = IsmChatStrings.reactedNotification(
    name.isEmpty ? IsmChatStrings.someone : name,
  );
  return emoji.isEmpty ? title : '$emoji $title';
}

/// The message that got the reaction: its text, or what kind it is.
String resolveReactionNotificationBody(IsmChatMqttActionModel actionModel) {
  final body = actionModel.body?.trim() ?? '';
  // Media without a caption has its type as the body.
  final isTypeName = body.startsWith('AttachmentMessage:');
  final type = isTypeName
      ? IsmChatCustomMessageType.fromString(body)
      : actionModel.customType;
  final label = _mediaLabel(type);
  if (label != null) return label;
  return body.isEmpty || isTypeName ? IsmChatStrings.message : body;
}

String? _mediaLabel(IsmChatCustomMessageType? type) => switch (type) {
      IsmChatCustomMessageType.image => IsmChatStrings.image,
      IsmChatCustomMessageType.video => IsmChatStrings.video,
      IsmChatCustomMessageType.audio => IsmChatStrings.audio,
      IsmChatCustomMessageType.file ||
      IsmChatCustomMessageType.multipleAttachments =>
        IsmChatStrings.document,
      IsmChatCustomMessageType.location => IsmChatStrings.location,
      IsmChatCustomMessageType.contact => IsmChatL10n.get('contact'),
      IsmChatCustomMessageType.plainText => IsmChatStrings.plainText,
      _ => null,
    };
