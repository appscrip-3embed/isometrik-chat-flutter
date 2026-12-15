// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
import 'dart:async';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/utilities.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/variables.dart';

/// Message status mixin for IsmChatMqttEventMixin.
///
/// This mixin contains methods for handling message delivery and read status events.
mixin IsmChatMqttEventMessageStatusMixin {
  /// Handles a message delivered event.
  ///
  /// * `actionModel`: The message delivered event model to handle
  // ignore: unused_element
  // This method is called from event_processing.dart via mixin composition
  void handleMessageDelivered(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin &&
        self is IsmChatMqttEventVariablesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      final vars = self as IsmChatMqttEventVariablesMixin;
      final conversation =
          await _conversationForStatusEvent(actionModel.conversationId);
      if (_skipStatusUpdateForOwnUser(utils, actionModel, conversation)) return;

      vars.deliverdActions.add(actionModel);
      vars.ismChatDeliveredDebounce.run(
        // Snapshot when the debounce fires, not when the event arrived: a
        // restarted debounce would otherwise drop the earlier snapshot.
        () => _applyReceipts(vars, vars.deliverdActions, read: false),
      );
    }
  }

  /// Handles a message read event.
  ///
  /// * `actionModel`: The message read event model to handle
  // ignore: unused_element
  // This method is called from event_processing.dart via mixin composition
  void handleMessageRead(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin &&
        self is IsmChatMqttEventVariablesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      final vars = self as IsmChatMqttEventVariablesMixin;
      final conversation =
          await _conversationForStatusEvent(actionModel.conversationId);
      if (_skipStatusUpdateForOwnUser(utils, actionModel, conversation)) return;
      vars.readActions.add(actionModel);
      vars.ismChatReadDebounce.run(
        () => _applyReceipts(vars, vars.readActions, read: true),
      );
    }
  }

  /// Handles a multiple message read event.
  ///
  /// * `actionModel`: The multiple message read event model to handle
  void handleMultipleMessageRead(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      final conversation =
          await _conversationForStatusEvent(actionModel.conversationId);
      if (_skipStatusUpdateForOwnUser(utils, actionModel, conversation)) return;
      final conversationId = actionModel.conversationId ?? '';
      // Group chats emit this event for a whole page of messages. Reuse each
      // row's existing map key. Keying by metaData.messageSentAt collapses
      // every incoming message onto "0" (MQTT metadata omits that field) and
      // the next DB reload deletes them from the screen.
      await IsmChatConfig.dbWrapper?.updateConversation(
        conversationId: conversationId,
        update: (conversation) {
          if (conversation == null) return null;
          final allMessages = conversation.messages ?? {};
          final modifiedMessages = <String, IsmChatMessageModel>{};
          for (final entry in allMessages.entries) {
            final message = entry.value;
            if (message.deliveredToAll == true && message.readByAll == true) {
              modifiedMessages[entry.key] = message;
              continue;
            }
            final isDelivered = message.deliveredTo
                ?.any((e) => e.userId == actionModel.userDetails?.userId);
            final isRead = message.readBy
                ?.any((e) => e.userId == actionModel.userDetails?.userId);
            final deliveredTo = message.deliveredTo ?? [];
            final readBy = message.readBy ?? [];
            var modified = message.copyWith(
              deliveredTo: isDelivered == true
                  ? deliveredTo
                  : [
                      ...deliveredTo,
                      MessageStatus(
                        userId: actionModel.userDetails?.userId ?? '',
                        timestamp: actionModel.sentAt,
                      ),
                    ],
              readBy: isRead == true
                  ? readBy
                  : [
                      ...readBy,
                      MessageStatus(
                        userId: actionModel.userDetails?.userId ?? '',
                        timestamp: actionModel.sentAt,
                      ),
                    ],
            );

            final readByAllValue =
                modified.readBy?.length == _othersToAckCount(conversation);
            final deliveredToAllValue = modified.deliveredTo?.length ==
                _othersToAckCount(conversation);

            modified = modified.copyWith(
              readByAll: readByAllValue,
              // If readByAll is true, deliveredToAll must also be true
              // (you can't read a message that hasn't been delivered)
              deliveredToAll: readByAllValue ? true : deliveredToAllValue,
            );

            modifiedMessages[entry.key] = modified;
          }
          return conversation.copyWith(
            messages: modifiedMessages,
            lastMessageDetails: conversation.lastMessageDetails?.copyWith(
              deliverCount: modifiedMessages.isEmpty
                  ? 1
                  : modifiedMessages.values.last.deliveredTo?.length ?? 0,
              readCount: modifiedMessages.isEmpty
                  ? 1
                  : modifiedMessages.values.last.readBy?.length ?? 0,
              readBy: modifiedMessages.isEmpty
                  ? []
                  : modifiedMessages.values.last.readBy,
              deliveredTo: modifiedMessages.isEmpty
                  ? []
                  : modifiedMessages.values.last.deliveredTo,
            ),
          );
        },
      );
      if (IsmChatUtility.chatPageControllerRegistered) {
        var controller = IsmChatUtility.chatPageController;
        if (controller.conversation?.conversationId ==
            actionModel.conversationId) {
          await controller.getMessagesFromDB(actionModel.conversationId ?? '');
          controller.update();
        }
      }
      if (IsmChatUtility.conversationControllerRegistered) {
        await IsmChatUtility.conversationController.getConversationsFromDB();
      }
    }
  }

  /// Handles a message delete for everyone event.
  ///
  /// * `actionModel`: The message delete for everyone event model to handle
  void handleMessageDelelteForEveryOne(
      IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      if (utils.shouldSkipSameDeviceMqttEcho(actionModel)) return;
      final targetIds = _deleteForAllTargetIds(actionModel);
      if (targetIds.isEmpty) return;
      final conversationId = actionModel.conversationId ?? '';
      await IsmChatConfig.dbWrapper?.updateConversation(
        conversationId: conversationId,
        // Only the deleted messages; the preview comes from the details.
        scope: IsmChatMessageScope.messageIds(targetIds),
        update: (conversation) {
          if (conversation == null) return null;
          final allMessages =
              Map<String, IsmChatMessageModel>.from(conversation.messages ?? {});
          if (allMessages.isEmpty) return null;
          var changed = false;
          IsmChatMessageModel? patchedLastMessage;
          final lastId = conversation.lastMessageDetails?.messageId.trim() ?? '';
          for (final messageId in targetIds) {
            final located = _storedMessage(allMessages, messageId);
            if (located == null) continue;
            final updated = located.message.copyWith(
              customType: IsmChatCustomMessageType.deletedForEveryone,
              reactions: [],
            );
            located.messages[located.storageKey] = updated;
            changed = true;
            if (lastId.isNotEmpty && messageId == lastId) {
              patchedLastMessage = updated;
            }
          }
          if (!changed) return null;
          var next = conversation.copyWith(messages: allMessages);
          if (patchedLastMessage != null) {
            next = next.copyWith(
              lastMessageDetails: next.lastMessageDetails?.copyWith(
                customType: IsmChatCustomMessageType.deletedForEveryone,
                body: IsmChatUtility.lastMessageBodyForConversationSync(
                  patchedLastMessage!,
                ),
              ),
            );
          }
          return next;
        },
      );

      if (IsmChatUtility.chatPageControllerRegistered) {
        final controller = IsmChatUtility.chatPageController;
        if (controller.conversation?.conversationId ==
            actionModel.conversationId) {
          await controller.getMessagesFromDB(actionModel.conversationId ?? '');
          controller.update();
        }
      }
      if (IsmChatUtility.conversationControllerRegistered) {
        unawaited(
          IsmChatUtility.conversationController.getConversationsFromDB(),
        );
      }
    }
  }

  /// Handles `messagesDeleteLocal` (delete for me) on the user's Status topic.
  ///
  /// Only affects this account's local cache; must propagate to other devices
  /// logged into the same user (same rules as delete-for-everyone echoes).
  void handleMessageDeleteLocal(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      if (!utils.isSenderMe(actionModel.userDetails?.userId)) return;
      if (utils.shouldSkipSameDeviceMqttEcho(actionModel)) return;
      final targetIds = _deleteForAllTargetIds(actionModel);
      if (targetIds.isEmpty) return;
      final targetIdSet = targetIds.toSet();
      final conversationId = actionModel.conversationId ?? '';
      await IsmChatConfig.dbWrapper?.updateConversation(
        conversationId: conversationId,
        update: (conversation) {
          if (conversation == null) return null;
          final allMessages =
              Map<String, IsmChatMessageModel>.from(conversation.messages ?? {});
          if (allMessages.isEmpty) return null;
          final beforeCount = allMessages.length;
          allMessages.removeWhere(
            (_, value) => targetIdSet.contains(value.messageId),
          );
          if (allMessages.length == beforeCount) return null;
          return _conversationWithResyncedLastMessage(
            conversation.copyWith(messages: allMessages),
            conversationId,
          );
        },
      );

      if (IsmChatUtility.chatPageControllerRegistered) {
        final controller = IsmChatUtility.chatPageController;
        if (controller.conversation?.conversationId ==
            actionModel.conversationId) {
          await controller.getMessagesFromDB(actionModel.conversationId ?? '');
          controller.update();
        }
      }
      if (IsmChatUtility.conversationControllerRegistered) {
        unawaited(
          IsmChatUtility.conversationController.getConversationsFromDB(),
        );
      }
    }
  }
}

/// Number of *other* participants that must acknowledge a message for it to be
/// considered delivered/read by all.
///
/// For 1-1 chats there is always exactly one other participant, so we must not
/// derive this from [IsmChatConversationModel.membersCount]: 1-1 conversations
/// are frequently created with `membersCount` of `1` or `null`, which made the
/// old `membersCount - 1` evaluate to `0`/`-1`. That never matched
/// `readBy.length`/`deliveredTo.length` (always 1 once the opponent acted), so
/// real-time delivered/read ticks stayed stuck until an API status re-sync.
/// Group behaviour is unchanged (`membersCount - 1`).
int _othersToAckCount(IsmChatConversationModel? conversation) {
  if (conversation?.isGroup ?? false) {
    return (conversation?.membersCount ?? 0) - 1;
  }
  return 1;
}

/// Applies a burst of delivered ([read] false) or read receipts from [queue],
/// with one read-modify-write per conversation.
///
/// Each write decodes and re-encodes the whole stored conversation, every
/// message included, and every receipt also reloaded the whole chat list. A
/// group message read by 50 members did both 50 times. The chat-list row is
/// now updated in place instead.
Future<void> _applyReceipts(
  IsmChatMqttEventVariablesMixin vars,
  List<IsmChatMqttActionModel> queue, {
  required bool read,
}) async {
  final byConversation = <String, List<IsmChatMqttActionModel>>{};
  for (final action in List<IsmChatMqttActionModel>.from(queue)) {
    byConversation.putIfAbsent(action.conversationId ?? '', () => []).add(action);
  }
  for (final MapEntry(key: conversationId, value: actions)
      in byConversation.entries) {
    if (vars.isMqttDisposed) return;
    // The stored copies this burst changed, for the open chat's list.
    final saved = <String, IsmChatMessageModel>{};
    // Read and write inside the per-conversation queue so a receipt cannot
    // save a snapshot that is missing a message inserted meanwhile.
    IsmChatConversationModel? apply(IsmChatConversationModel? conversation) {
      saved.clear();
      final messages = conversation?.messages;
      if (conversation == null || messages == null || messages.isEmpty) {
        return null;
      }
      // Index once: a lookup per receipt scanned every stored message.
      final keyById = <String, String>{
        for (final entry in messages.entries)
          if (entry.value.messageId?.isNotEmpty == true)
            entry.value.messageId!: entry.key,
      };
      final othersToAck = _othersToAckCount(conversation);
      final lastId = conversation.lastMessageDetails?.messageId.trim() ?? '';
      IsmChatMessageModel? previewMessage;
      var changed = false;
      for (final action in actions) {
        // Keep the key the row was stored under. [message.key] can differ
        // when metadata has no messageSentAt.
        final storageKey = keyById[action.messageId ?? ''];
        final message = storageKey == null ? null : messages[storageKey];
        if (storageKey == null || message == null) continue;
        final userId = action.userDetails?.userId ?? '';
        final deliveredTo = message.deliveredTo ??= [];
        if (!deliveredTo.any((e) => e.userId == userId)) {
          deliveredTo.add(MessageStatus(userId: userId, timestamp: action.sentAt));
        }
        if (read) {
          final readBy = message.readBy ??= [];
          if (!readBy.any((e) => e.userId == userId)) {
            readBy.add(MessageStatus(userId: userId, timestamp: action.sentAt));
          }
          message.readByAll = readBy.length == othersToAck;
        }
        // Read implies delivered: a late delivery receipt must not clear it.
        message.deliveredToAll = message.readByAll == true ||
            deliveredTo.length == othersToAck;
        messages[storageKey] = message;
        saved[action.messageId ?? ''] = message;
        changed = true;
        // Only the previewed message's ticks belong on the chat-list row; a
        // late receipt for an older message used to overwrite them.
        if (lastId.isEmpty || message.messageId == lastId) {
          previewMessage = message;
        }
      }
      if (!changed) return null;
      return conversation.copyWith(
        messages: messages,
        lastMessageDetails: previewMessage == null
            ? conversation.lastMessageDetails
            : conversation.lastMessageDetails?.copyWith(
                deliverCount: previewMessage.deliveredTo?.length,
                deliveredTo: previewMessage.deliveredTo,
                readCount: read ? previewMessage.readBy?.length : null,
                readBy: read ? previewMessage.readBy : null,
              ),
      );
    }

    // Only the rows these receipts are for, not the whole history.
    final scope = IsmChatMessageScope.messageIds(
      actions.map((action) => action.messageId ?? ''),
    );
    try {
      final IsmChatConversationModel? updated;
      if (IsmChatUtility.conversationControllerRegistered) {
        updated = await IsmChatUtility.conversationController
            .updateConversationRow(
          conversationId: conversationId,
          save: apply,
          scope: scope,
        );
      } else {
        updated = await IsmChatConfig.dbWrapper?.updateConversation(
          conversationId: conversationId,
          scope: scope,
          update: apply,
        );
      }
      // The open chat takes the new ticks in memory. Reading the whole chat
      // back for each burst cost a full decode and a rebuild of every row.
      if (updated != null && IsmChatUtility.chatPageControllerRegistered) {
        final page = IsmChatUtility.chatPageController;
        if (!page.applyReceiptsInMemory(conversationId, saved)) {
          page.scheduleMessagesReload(conversationId);
        }
      }
    } catch (e, st) {
      // One failing chat must not hold back the others. Ticks are re-synced
      // from the API when the chat opens.
      IsmChatLog.error('Applying message receipts failed: $e', st);
    }
    final handled = actions.toSet();
    queue.removeWhere(handled.contains);
  }
}

/// Loads the conversation row used by deliver/read guards and receipt updates.
Future<IsmChatConversationModel?> _conversationForStatusEvent(
  String? conversationId,
) async {
  final id = conversationId?.trim() ?? '';
  if (id.isEmpty) return null;
  // The guards read conversation details only, never its messages.
  return IsmChatConfig.dbWrapper?.getConversation(
    id,
    scope: IsmChatMessageScope.none,
  );
}

/// Latest timeline row usable for conversation-list preview.
IsmChatMessageModel? _lastTimelineMessageForPreview(
  Iterable<IsmChatMessageModel> messages,
) {
  final sorted = messages.toList()..sort((a, b) => a.sentAt.compareTo(b.sentAt));
  for (var i = sorted.length - 1; i >= 0; i--) {
    final m = sorted[i];
    switch (m.customType) {
      case IsmChatCustomMessageType.conversationCreated:
      case IsmChatCustomMessageType.date:
      case IsmChatCustomMessageType.block:
      case IsmChatCustomMessageType.unblock:
        continue;
      default:
        return m;
    }
  }
  return null;
}

/// Recomputes [IsmChatConversationModel.lastMessageDetails] after rows are removed.
IsmChatConversationModel _conversationWithResyncedLastMessage(
  IsmChatConversationModel conversation,
  String conversationId,
) {
  final last = _lastTimelineMessageForPreview(
    conversation.messages?.values ?? const [],
  );
  if (last == null) return conversation;
  final base = conversation.lastMessageDetails;
  final lastDetails = base != null
      ? base.copyWith(
          sentByMe: last.sentByMe,
          senderId: last.senderInfo?.userId ?? last.initiatorId ?? '',
          senderName: last.senderInfo?.userName ??
              last.userName ??
              last.initiatorName ??
              '',
          showInConversation: true,
          sentAt: last.sentAt,
          messageType: last.messageType?.value ?? 0,
          messageId: last.messageId ?? '',
          conversationId: last.conversationId ?? conversationId,
          body: IsmChatUtility.lastMessageBodyForConversationSync(last),
          mentionedUsers: last.mentionedUsers ?? const [],
          customType: last.customType,
          action: last.action,
        )
      : LastMessageDetails(
          showInConversation: true,
          sentAt: last.sentAt,
          senderName: last.senderInfo?.userName ??
              last.userName ??
              last.initiatorName ??
              '',
          senderId: last.senderInfo?.userId ?? last.initiatorId ?? '',
          messageType: last.messageType?.value ?? 0,
          messageId: last.messageId ?? '',
          conversationId: last.conversationId ?? conversationId,
          body: IsmChatUtility.lastMessageBodyForConversationSync(last),
          mentionedUsers: last.mentionedUsers ?? const [],
          sentByMe: last.sentByMe,
          customType: last.customType,
          action: last.action,
        );
  return conversation.copyWith(
    lastMessageDetails: lastDetails,
    lastMessageSentAt: last.sentAt,
  );
}

/// Target message ids from delete-for-all / delete-local MQTT payloads.
///
/// Brokers may send either `messageIds` or a single `messageId`.
List<String> _deleteForAllTargetIds(IsmChatMqttActionModel action) {
  final fromList = action.messageIds ?? const <String>[];
  if (fromList.isNotEmpty) return fromList;
  final single = action.messageId?.trim() ?? '';
  if (single.isNotEmpty) return [single];
  return const [];
}

/// Whether to ignore a deliver/read MQTT action from the logged-in user.
///
/// Self-chat acks use the same [userId] as the sender; 1:1 events from "me" are
/// still ignored (multi-device echoes).
bool _skipStatusUpdateForOwnUser(
  IsmChatMqttEventUtilitiesMixin utils,
  IsmChatMqttActionModel action,
  IsmChatConversationModel? conversation,
) {
  if (conversation?.isSelfChat == true) return false;
  return utils.isSenderMe(action.userDetails?.userId);
}

/// One stored row, addressed by the key already used in the conversation map.
///
/// Receipt handlers must write back to [storageKey]. Replacing the row under
/// the message timestamp key drops it when that key does not match the key
/// used at insert time.
class _StoredMessage {
  _StoredMessage(this.messages, this.storageKey, this.message);

  final Map<String, IsmChatMessageModel> messages;
  final String storageKey;
  final IsmChatMessageModel message;
}

_StoredMessage? _storedMessage(
  Map<String, IsmChatMessageModel>? source,
  String? messageId,
) {
  if (source == null || messageId == null || messageId.isEmpty) return null;
  for (final entry in source.entries) {
    if (entry.value.messageId == messageId) {
      return _StoredMessage(source, entry.key, entry.value);
    }
  }
  return null;
}
