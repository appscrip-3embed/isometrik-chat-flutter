import 'dart:async';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/utilities.dart';
import 'package:isometrik_chat_flutter/src/controllers/mqtt/mixins/mqtt_event/variables.dart';

/// Group operations mixin for IsmChatMqttEventMixin.
///
/// This mixin contains methods for handling group-related events like member add/remove,
/// admin changes, and member join/leave.
mixin IsmChatMqttEventGroupOperationsMixin {
  /// Applies member add/remove delta from MQTT event to conversation members.
  IsmChatConversationModel _applyMemberDelta(
    IsmChatConversationModel conversation,
    IsmChatMqttActionModel actionModel,
  ) {
    final existingMembers = List<UserDetails>.from(conversation.members ?? []);
    final eventMembers = actionModel.members ?? const <UserDetails>[];
    final eventIds = eventMembers
        .map((e) => e.conversationMemberIdForApi)
        .where((id) => id.isNotEmpty)
        .toSet();
    var updated = conversation;

    if (actionModel.action == IsmChatActionEvents.addMember) {
      for (final member in eventMembers) {
        final id = member.conversationMemberIdForApi;
        if (id.isEmpty) continue;
        final existingIndex = existingMembers.indexWhere(
          (e) => e.matchesConversationMember(id),
        );
        // Re-add after remove must replace stale rows (e.g. old isAdmin flag).
        if (existingIndex >= 0) {
          existingMembers[existingIndex] = member;
        } else {
          existingMembers.add(member);
        }
      }
      updated = conversation.withoutLeftMembers(eventIds);
    } else if (actionModel.action == IsmChatActionEvents.membersRemove) {
      if (eventIds.isNotEmpty) {
        existingMembers.removeWhere(
          (e) => eventIds.any(e.matchesConversationMember),
        );
        updated = conversation.withLeftMembers(eventIds);
      }
    }

    return updated.copyWith(
      members: existingMembers,
      membersCount: existingMembers.length,
    );
  }

  /// Removes the subject user from [members] after a voluntary group leave MQTT
  /// event, or marks them as a member again after a join.
  IsmChatConversationModel _applyMemberLeaveDelta(
    IsmChatConversationModel conversation,
    IsmChatMqttActionModel actionModel,
  ) {
    final isJoin = actionModel.action == IsmChatActionEvents.memberJoin;
    if (!isJoin && actionModel.action != IsmChatActionEvents.memberLeave) {
      return conversation;
    }
    final subjectId = (actionModel.userDetails?.userId ??
            actionModel.memberId ??
            '')
        .trim();
    if (subjectId.isEmpty) {
      return conversation;
    }
    if (isJoin) return conversation.withoutLeftMembers([subjectId]);

    final existingMembers = List<UserDetails>.from(conversation.members ?? [])
      ..removeWhere((member) => member.userId.trim() == subjectId);

    return conversation.withLeftMembers([subjectId]).copyWith(
      members: existingMembers,
      membersCount: existingMembers.length,
    );
  }

  /// Handles a group remove and add user event.
  ///
  /// * `actionModel`: The group remove and add user event model to handle
  void handleGroupRemoveAndAddUser(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin &&
        self is IsmChatMqttEventVariablesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      final vars = self as IsmChatMqttEventVariablesMixin;
      // Process self-initiated add/remove so the actor sees the center banner.
      if (!vars.markActionHandled(actionModel)) return;

      if (!IsmChatUtility.conversationControllerRegistered) {
        return;
      }
      final conversationController = IsmChatUtility.conversationController;

      final initiator =
          IsmChatGroupSystemMessageCoordinator.resolveInitiator(actionModel);
      final sentByMe = utils.isSenderMe(initiator.id);

      final saved = await IsmChatGroupSystemMessageCoordinator.persistSystemMessage(
        actionModel: actionModel,
        sentByMe: sentByMe,
        transformBeforeSave: (conv) => _applyMemberDelta(conv, actionModel),
        unreadMessagesCount:
            actionModel.action == IsmChatActionEvents.membersRemove ? 0 : null,
      );
      if (saved != null) {
        await IsmChatGroupSystemMessageCoordinator.refreshOpenChatPage(
          actionModel,
          lastMessageDetails: saved.lastMessageDetails,
          syncInMemoryConversation:
              (conv) => _applyMemberDelta(conv, actionModel),
        );
        await conversationController.getConversationsFromDB();
      } else if (actionModel.action == IsmChatActionEvents.addMember &&
          IsmChatGroupSystemMessageCoordinator.isCurrentUserAmongAddedMembers(
            actionModel,
          )) {
        // No local row yet — fetch from server so the list shows the new group.
        await conversationController.getChatConversations();
      } else {
        await conversationController.getConversationsFromDB();
      }

      if (IsmChatUtility.chatPageControllerRegistered) {
        final chatPageController = IsmChatUtility.chatPageController;
        if (actionModel.conversationId ==
            chatPageController.conversation?.conversationId) {
          await chatPageController.getConverstaionDetails(isLoading: false);
        }
      }
    }
  }

  /// Handles a member join and leave event.
  ///
  /// * `actionModel`: The member join and leave event model to handle
  void handleMemberJoinAndLeave(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin &&
        self is IsmChatMqttEventVariablesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      final vars = self as IsmChatMqttEventVariablesMixin;
      if (!vars.markActionHandled(actionModel)) return;

      if (!IsmChatUtility.conversationControllerRegistered) {
        return;
      }
      final conversationController = IsmChatUtility.conversationController;

      final subjectId = (actionModel.userDetails?.userId ??
              actionModel.memberId ??
              '')
          .trim();
      final sentByMe = utils.isSenderMe(subjectId);

      IsmChatConversationModel applyLeaveDelta(IsmChatConversationModel conv) =>
          _applyMemberLeaveDelta(conv, actionModel);

      await IsmChatGroupSystemMessageCoordinator.persistAndRefreshOpenChat(
        actionModel: actionModel,
        sentByMe: sentByMe,
        transformBeforeSave: applyLeaveDelta,
        syncInMemoryConversation: applyLeaveDelta,
      );

      await conversationController.getConversationsFromDB();

      if (IsmChatUtility.chatPageControllerRegistered) {
        final controller = IsmChatUtility.chatPageController;
        if (controller.conversation?.conversationId ==
            actionModel.conversationId) {
          await controller.getConverstaionDetails(isLoading: false);
        }
      }
    }
  }

  /// Applies a group switched between public and private to the chat list, the
  /// open chat, group info and the local DB.
  ///
  /// Not skipped for the current user's own change: it can come from another
  /// device (e.g. web).
  Future<void> handleGroupTypeUpdate(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is! IsmChatMqttEventUtilitiesMixin ||
        self is! IsmChatMqttEventVariablesMixin) {
      return;
    }
    final utils = self as IsmChatMqttEventUtilitiesMixin;
    final vars = self as IsmChatMqttEventVariablesMixin;
    if (!vars.markActionHandled(actionModel)) return;
    if (!IsmChatUtility.conversationControllerRegistered) return;
    final conversationController = IsmChatUtility.conversationController;

    final type = actionModel.conversationType;
    final conversationId = actionModel.conversationId ?? '';
    final known = await IsmChatGroupSystemMessageCoordinator
        .resolveConversation(conversationId);
    if (vars.isMqttDisposed) return;
    if (type == null || known == null) {
      await conversationController.getChatConversations();
      return;
    }

    IsmChatConversationModel withType(IsmChatConversationModel conv) =>
        conv.copyWith(conversationType: type);

    if (IsmChatUtility.chatPageControllerRegistered) {
      final page = IsmChatUtility.chatPageController;
      if (page.conversation?.conversationId == conversationId) {
        // A details request already running can still return the old type.
        page
          ..groupTypeRevision += 1
          ..conversation = withType(page.conversation!);
      }
    }

    await IsmChatGroupSystemMessageCoordinator.persistAndRefreshOpenChat(
      actionModel: actionModel,
      sentByMe: utils.isSenderMe(
        IsmChatGroupSystemMessageCoordinator.resolveInitiator(actionModel).id,
      ),
      transformBeforeSave: withType,
      syncInMemoryConversation: withType,
    );
    if (vars.isMqttDisposed) return;
    await conversationController.getConversationsFromDB();
  }

  /// Updates [isAdmin] on the affected member in local conversation state.
  IsmChatConversationModel _applyAdminDelta(
    IsmChatConversationModel conversation,
    IsmChatMqttActionModel actionModel, {
    required bool isAdmin,
  }) {
    final targetId = (actionModel.memberId ??
            actionModel.members?.firstOrNull?.conversationMemberIdForApi ??
            '')
        .trim();
    if (targetId.isEmpty) return conversation;

    final members = List<UserDetails>.from(conversation.members ?? []);
    for (var i = 0; i < members.length; i++) {
      if (members[i].matchesConversationMember(targetId)) {
        members[i] = members[i].copyWith(isAdmin: isAdmin);
        break;
      }
    }
    return conversation.copyWith(members: members);
  }

  /// Handles an admin remove and add event.
  ///
  /// * `actionModel`: The admin remove and add event model to handle
  void handleAdminRemoveAndAdd(IsmChatMqttActionModel actionModel) async {
    final self = this;
    if (self is IsmChatMqttEventUtilitiesMixin &&
        self is IsmChatMqttEventVariablesMixin) {
      final utils = self as IsmChatMqttEventUtilitiesMixin;
      final vars = self as IsmChatMqttEventVariablesMixin;
      // Don't skip if sender is me - we want to receive the event and message
      // when we make someone admin or remove admin
      if (!vars.markActionHandled(actionModel)) return;

      if (!IsmChatUtility.conversationControllerRegistered) {
        return;
      }
      final conversationController = IsmChatUtility.conversationController;

      final initiator =
          IsmChatGroupSystemMessageCoordinator.resolveInitiator(actionModel);
      final sentByMe = utils.isSenderMe(initiator.id);

      final isAddAdmin = actionModel.action == IsmChatActionEvents.addAdmin;
      final isRemoveAdmin =
          actionModel.action == IsmChatActionEvents.removeAdmin;
      final adminFlag =
          isAddAdmin ? true : (isRemoveAdmin ? false : null);

      IsmChatConversationModel applyAdminDelta(IsmChatConversationModel conv) {
        if (adminFlag == null) return conv;
        return _applyAdminDelta(conv, actionModel, isAdmin: adminFlag);
      }

      await IsmChatGroupSystemMessageCoordinator.persistAndRefreshOpenChat(
        actionModel: actionModel,
        sentByMe: sentByMe,
        transformBeforeSave:
            adminFlag != null ? applyAdminDelta : null,
        syncInMemoryConversation:
            adminFlag != null ? applyAdminDelta : null,
      );

      await conversationController.getConversationsFromDB();

      if (IsmChatUtility.chatPageControllerRegistered) {
        final chatPageController = IsmChatUtility.chatPageController;
        if (actionModel.conversationId ==
            chatPageController.conversation?.conversationId) {
          if (adminFlag != null) {
            final targetId = (actionModel.memberId ??
                    actionModel.members?.firstOrNull
                        ?.conversationMemberIdForApi ??
                    '')
                .trim();
            if (targetId.isNotEmpty) {
              chatPageController.groupMembers = chatPageController.groupMembers
                  .map(
                    (m) => m.matchesConversationMember(targetId)
                        ? m.copyWith(isAdmin: adminFlag)
                        : m,
                  )
                  .toList();
            }
          }
          await chatPageController.getConverstaionDetails(isLoading: false);
        }
      }

      if (actionModel.memberId ==
              IsmChatConfig.communicationConfig.userConfig.userId &&
          IsmChatUtility.conversationControllerRegistered) {
        await IsmChatUtility.conversationController.getChatConversations();
      }
    }
  }
}
