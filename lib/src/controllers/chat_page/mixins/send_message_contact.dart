part of '../chat_page_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// Mixin for handling contact message sending in the chat page controller.
///
/// This mixin provides functionality for sending contact messages.
/// It depends on:
/// - `createConversation()` from send_message_core mixin
/// - `sendMessage()` from send_message_core mixin
mixin IsmChatPageSendMessageContactMixin {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  /// Sends a contact message.
  ///
  /// [conversationId] - ID of the conversation
  /// [userId] - ID of the user
  /// [contacts] - List of contacts to send
  ///
  /// Note: This method requires `createConversation` and `sendMessage`
  /// to be available through other mixins on the controller.
  void sendContact({
    required String conversationId,
    required String userId,
    required List<Contact> contacts,
  }) async {
    // Note: createConversation is provided by send_message_core mixin
    conversationId = await _controller.createConversation(
        conversationId: conversationId, userId: userId);
    if (_controller._abortSendWithoutConversation(conversationId)) return;
    final sentAt = DateTime.now().millisecondsSinceEpoch;
    final contactMessage = IsmChatMessageModel(
      body: IsmChatStrings.contact,
      conversationId: conversationId,
      senderInfo: _controller.currentUser,
      customType: _controller.isreplying
          ? IsmChatCustomMessageType.reply
          : IsmChatCustomMessageType.contact,
      deliveredToAll: false,
      messageId: '',
      messageType: _controller.isreplying
          ? IsmChatMessageType.reply
          : IsmChatMessageType.normal,
      messagingDisabled: false,
      parentMessageId:
          _controller.isreplying ? _controller.replayMessage?.messageId : '',
      readByAll: false,
      sentAt: sentAt,
      sentByMe: true,
      deviceId: IsmChatConfig.communicationConfig.projectConfig.deviceId,
      metaData: IsmChatMetaData(
        messageSentAt: sentAt,
        contacts: contacts
            .map(
              (e) => IsmChatContactMetaDatModel(
                contactId: e.id,
                contactName: e.safeDisplayName,
                // avatarBytesString keeps the `[1, 2, 3]` form the message
                // bubble decodes. Photo.toString() is not a byte list in 2.x.
                contactImageUrl: e.avatarBytesString,
                contactIdentifier: e.primaryPhoneNumber,
              ),
            )
            .toList(),
        replyMessage: _controller.isreplying
            ? IsmChatReplyMessageModel(
                forMessageType: IsmChatCustomMessageType.contact,
                parentMessageMessageType: _controller.replayMessage?.customType,
                parentMessageInitiator: _controller.replayMessage?.sentByMe,
                parentMessageBody:
                    _controller.getMessageBody(_controller.replayMessage),
                parentMessageUserId:
                    _controller.replayMessage?.senderInfo?.userId,
                parentMessageUserName:
                    _controller.replayMessage?.senderInfo?.userName ?? '',
              )
            : null,
      ),
    );

    // Composed inside a thread? Stamp the echo so the row, the pending
    // save and the API call agree; no-op for channel sends.
    IsmChatThreadCoordinator.stampThreadTarget(
      contactMessage,
      _controller.threadSendTarget,
    );
    _controller.addLocalOutgoingRow(contactMessage);
    unawaited(_controller.scrollDown());
    _controller.isreplying = false;

    // Held before the pending save, so a flush cannot send it as well.
    final releaseSend =
        IsmChatInFlightSends.hold(contactMessage.conversationId, sentAt);
    try {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(contactMessage, IsmChatDbBox.pending);
        _controller.updateLastMessagOnCurrentTime(contactMessage);
      }

      final notificationTitle =
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '';
      // Note: sendMessage is provided by send_message_core mixin
      await _controller.sendMessage(
        metaData: contactMessage.metaData,
        deviceId: contactMessage.deviceId ?? '',
        body: contactMessage.body,
        customType: contactMessage.customType?.value ?? '',
        createdAt: contactMessage.sentAt,
        conversationId: contactMessage.conversationId ?? '',
        messageType: contactMessage.messageType?.value ?? 0,
        notificationBody: IsmChatStrings.sentContact,
        notificationTitle: notificationTitle,
        isBroadcast: _controller.isBroadcast,
        parentMessageId: contactMessage.parentMessageId,
        localEcho: contactMessage,
      );
    } finally {
      releaseSend();
    }
  }
}
