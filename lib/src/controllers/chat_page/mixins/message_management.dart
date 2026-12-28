part of '../chat_page_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// Message management mixin for IsmChatPageController.
///
/// This mixin handles message reading, deletion, updates, and typing notifications.
mixin IsmChatPageMessageManagementMixin on GetxController {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  /// Reads a specific message.
  Future<void> readMessage({
    required String conversationId,
    required String messageId,
  }) async {
    await IsmChatMarkUnreadCoordinator.read(
      conversationId,
      () => _controller.viewModel.readMessage(
        conversationId: conversationId,
        messageId: messageId,
      ),
    );
  }

  /// Reads all messages in the conversation.
  Future<void> readAllMessages() async {
    final conversationId = _controller.conversation?.conversationId ?? '';
    await IsmChatMarkUnreadCoordinator.read(
      conversationId,
      () => _controller.viewModel.readAllMessages(
        conversationId: conversationId,
        timestamp: _controller.messages.isNotEmpty
            ? DateTime.now().millisecondsSinceEpoch
            : _controller.conversation?.lastMessageSentAt ?? 0,
      ),
    );
  }

  /// Marks the open chat unread (header menu) and returns to the list.
  Future<void> markConversationUnread() async {
    final conv = _controller.conversation;
    final convId = conv?.conversationId?.trim() ?? '';
    if (convId.isEmpty) return;
    final last = conv?.lastMessageDetails;
    final lastSentAt = last?.sentAt ?? 0;
    if (lastSentAt <= 0) return;

    // Rewind the server read cursor to just before the latest message.
    final rewindTs = lastSentAt > 1 ? lastSentAt - 1 : 0;
    await _controller.viewModel.readAllMessages(
      conversationId: convId,
      timestamp: rewindTs,
    );

    await _controller.conversationController.updateConversationRow(
      conversationId: convId,
      show: (row) => row.copyWith(unreadMessagesCount: 1),
      save: (stored) => stored?.copyWith(unreadMessagesCount: 1),
    );
    await _controller.conversationController.getConversationsFromDB();
    if (Get.isRegistered<IsmChatMqttController>()) {
      unawaited(
        Get.find<IsmChatMqttController>().getChatConversationsUnreadCount(),
      );
    }
    if (IsmChat.i.chatPageTag == null) {
      IsmChatRoute.goBack<void>();
    }
  }

  /// Minimum gap between typing notifications for one chat. Receivers keep
  /// a typist shown for 4 s after each one (see `handleTypingEvent`).
  static const Duration _typingNotifyInterval = Duration(seconds: 3);

  /// Notifies typing status to other users.
  ///
  /// Sends on the first keystroke, then at most once per
  /// [_typingNotifyInterval] while typing continues. The old version waited
  /// 2 s before the first send (a short message arrived before its
  /// "typing…"), sent once per 6 s (the indicator dropped out mid-typing),
  /// and its timer still fired after the chat was closed.
  void notifyTyping() {
    final conversationId = _controller.conversation?.conversationId ?? '';
    if (conversationId.isEmpty) return;
    final now = DateTime.now();
    final last = _controller._typingNotifiedAt;
    if (last != null &&
        _controller._typingNotifiedConversationId == conversationId &&
        now.difference(last) < _typingNotifyInterval) {
      return;
    }
    _controller
      .._typingNotifiedAt = now
      .._typingNotifiedConversationId = conversationId;
    unawaited(
      _controller.viewModel.notifyTyping(conversationId: conversationId),
    );
  }

  /// Updates the last message in the conversation.
  ///
  /// The chat-list row changes before the first await, so the list is right
  /// as soon as it is visible.
  Future<bool> updateLastMessage() async {
    // Runs on every back press from the chat page. Another chat can open on
    // this shared controller while this runs, so read everything now.
    final conversationId = _controller.conversation?.conversationId ?? '';
    final openGeneration = _controller.chatOpenGeneration;
    final lastMessage = _controller.messages.lastOrNull;
    bool isSameChat() =>
        !_controller.isClosed &&
        openGeneration == _controller.chatOpenGeneration &&
        (_controller.conversation?.conversationId ?? '') == conversationId;

    final draftSaved = _controller.flushComposerDraft();
    if (!_controller.didReactedLast) {
      // Saved against the latest stored row, inside the write queue: this
      // used to race MQTT inserts.
      final saved =
          await _controller.conversationController.updateConversationRow(
        conversationId: conversationId,
        show: (row) => lastMessage != null &&
                _controller.conversationController
                    .canPreviewMessage(lastMessage, row)
            ? _withLastMessage(row, lastMessage)
            : row,
        save: (stored) {
          if (stored == null || stored.messages?.isNotEmpty != true) {
            return null;
          }
          // The open chat can have newer details, such as the server id.
          final latest =
              (isSameChat() ? _controller.messages.lastOrNull : null) ??
                  lastMessage;
          return latest == null ? stored : _withLastMessage(stored, latest);
        },
      );
      await draftSaved;
      if (saved != null) {
        await _controller.conversationController.getConversationsFromDB();
      }
    } else {
      await draftSaved;
      await _controller.conversationController.getChatConversations();
    }

    // Deleting the controller would break a chat that opened on it meanwhile.
    if (isSameChat() &&
        IsmChatUtility.chatPageControllerRegistered &&
        identical(IsmChatUtility.chatPageController, _controller)) {
      await Get.delete<IsmChatPageController>(
          force: true, tag: IsmChat.i.chatPageTag);
    }
    unawaited(
        Get.find<IsmChatMqttController>().getChatConversationsUnreadCount());

    return true;
  }

  /// [conversation] with [lastMessage] as its preview and nothing unread,
  /// unless a message in it was marked unread.
  IsmChatConversationModel _withLastMessage(
    IsmChatConversationModel conversation,
    IsmChatMessageModel lastMessage,
  ) {
    if (lastMessage.customType == IsmChatCustomMessageType.removeMember) {
      return conversation;
    }
    final preview = conversation.lastMessageDetails;
    if (preview != null &&
        preview.messageId.isNotEmpty &&
        preview.sentAt == lastMessage.sentAt &&
        (lastMessage.messageId ?? '').isEmpty) {
      // The send was confirmed before the chat page reloaded its row. Keep
      // the server id, or the list would show the message as still sending.
      return IsmChatMarkUnreadCoordinator.afterRead(conversation, conversation);
    }
    final next = conversation.copyWith(
      lastMessageDetails: conversation.lastMessageDetails?.copyWith(
        audioOnly: lastMessage.audioOnly,
        meetingId: lastMessage.meetingId,
        meetingType: lastMessage.meetingType,
        callDurations: lastMessage.callDurations,
        sentByMe: lastMessage.sentByMe,
        showInConversation: true,
        senderId: lastMessage.senderInfo?.userId ?? '',
        sentAt: conversation
                    .lastMessageDetails?.reactionType?.isNotEmpty ==
                true
            ? conversation.lastMessageDetails?.sentAt
            : lastMessage.sentAt,
        senderName: [
          IsmChatCustomMessageType.removeAdmin,
          IsmChatCustomMessageType.addAdmin,
          IsmChatCustomMessageType.memberJoin,
          IsmChatCustomMessageType.memberLeave,
        ].contains(lastMessage.customType)
            ? lastMessage.userName?.isNotEmpty == true
                ? lastMessage.userName
                : lastMessage.initiatorName ?? ''
            : conversation.isGroup ?? false
                ? lastMessage.senderInfo?.userName
                : lastMessage.chatName,
        messageType: lastMessage.messageType?.value ?? 0,
        messageId: lastMessage.messageId ?? '',
        conversationId: lastMessage.conversationId ?? '',
        body: IsmChatUtility.lastMessageBodyForConversationSync(lastMessage),
        mentionedUsers: lastMessage.mentionedUsers ?? const [],
        action: lastMessage.action,
        customType: lastMessage.customType,
        readCount: lastMessage.messageId?.isNotEmpty == true
            ? conversation.isGroup ?? false
                ? lastMessage.readByAll ?? false
                    ? conversation.membersCount
                    : lastMessage.lastReadAt?.length
                : lastMessage.readByAll ?? false
                    ? 1
                    : 0
            : 0,
        deliveredTo: lastMessage.messageId?.isNotEmpty == true
            ? lastMessage.deliveredTo
            : [],
        readBy: lastMessage.messageId?.isNotEmpty == true
            ? lastMessage.readBy
            : [],
        deliverCount: lastMessage.messageId?.isNotEmpty == true
            ? conversation.isGroup ?? false
                ? lastMessage.deliveredToAll ?? false
                    ? conversation.membersCount
                    : 0
                : lastMessage.deliveredToAll ?? false
                    ? 1
                    : 0
            : 0,
        members: lastMessage.members
                ?.map((e) => e.memberName ?? '')
                .toList() ??
            [],
        initiatorId: lastMessage.initiatorId,
        metaData: lastMessage.metaData,
        isInvalidMessage: lastMessage.isInvalidMessage,
      ),
    );
    return IsmChatMarkUnreadCoordinator.afterRead(conversation, next);
  }

  /// Updates the unread message count for the conversation.
  Future<void> updateUnreadMessgaeCount() async {
    final saved =
        await _controller.conversationController.updateConversationRow(
      conversationId: _controller.conversation?.conversationId ?? '',
      show: (row) => IsmChatMarkUnreadCoordinator.afterRead(row, row),
      save: (stored) => stored == null
          ? null
          : IsmChatMarkUnreadCoordinator.afterRead(stored, stored),
    );
    if (saved != null) {
      await _controller.conversationController.getConversationsFromDB();
    }
  }

  /// Deletes message for everyone.
  Future<void> deleteMessageForEveryone(
    IsmChatMessages messages,
  ) async {
    final deleted =
        await _controller.viewModel.deleteMessageForEveryone(messages);
    if (!deleted) {
      return;
    }
    final pendingOnly = IsmChatMessages.from(messages)
      ..removeWhere((key, value) => (value.messageId ?? '').trim().isNotEmpty);
    if (pendingOnly.isNotEmpty) {
      await IsmChatConfig.dbWrapper?.removePendingMessage(
        _controller.conversation?.conversationId ?? '',
        pendingOnly,
      );
    }
  }

  /// Deletes message for me only.
  Future<void> deleteMessageForMe(
    IsmChatMessages messages,
  ) async {
    final deleted = await _controller.viewModel.deleteMessageForMe(messages);
    if (!deleted) {
      return;
    }
    final pendingOnly = IsmChatMessages.from(messages)
      ..removeWhere((key, value) => (value.messageId ?? '').trim().isNotEmpty);
    if (pendingOnly.isNotEmpty) {
      await IsmChatConfig.dbWrapper?.removePendingMessage(
        _controller.conversation?.conversationId ?? '',
        pendingOnly,
      );
    }
  }

  /// Clears all messages in the conversation.
  Future<void> clearAllMessages(String conversationId,
      {bool fromServer = true}) async {
    final success = await _controller.viewModel.clearAllMessages(
        conversationId: conversationId, fromServer: fromServer);
    _controller.showDownSideButton = false;
    if (success) {
      IsmChatUtility.showToast(IsmChatStrings.chatClearedSuccessfully);
    }
  }

  /// Checks if all selected messages are from the current user.
  bool isAllMessagesFromMe() => _controller.selectedMessage.every(
        (e) => e.sentByMe,
      );

  /// Checks if any selected message is deleted for everyone.
  bool isAnyMessageDeletedForEveryone() => _controller.selectedMessage
      .any((e) => e.customType == IsmChatCustomMessageType.deletedForEveryone);
}


