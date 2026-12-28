part of '../chat_page_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// Core mixin for message sending functionality in the chat page controller.
///
/// This mixin provides the core message sending methods including:
/// - `sendMessage()` - Generic message sending method
/// - `sendTextMessage()` - Text message sending
/// - `sendAboutTextMessage()` - About text message sending
/// - `createConversation()` - Conversation creation
///
/// This mixin depends on:
/// - `sendBroadcastMessage()` from send_message_broadcast mixin (for broadcast messages)
mixin IsmChatPageSendMessageCoreMixin {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  /// Core method for sending messages.
  ///
  /// Handles sending messages through various channels:
  /// - Paid wallet messages (if configured)
  /// - Regular messages
  /// - Broadcast messages
  ///
  /// [messageType] - Type of the message
  /// [deviceId] - Device ID
  /// [conversationId] - ID of the conversation
  /// [body] - Message body
  /// [createdAt] - Timestamp when the message was created
  /// [notificationBody] - Notification body text
  /// [notificationTitle] - Notification title
  /// [customType] - Custom message type
  /// [parentMessageId] - Optional parent message ID for replies
  /// [metaData] - Optional message metadata
  /// [mentionedUsers] - Optional mentioned users
  /// [attachments] - Optional attachments
  /// [isBroadcast] - Whether this is a broadcast message
  /// [sendPushNotification] - Whether to send push notification
  /// [encrypted] - Whether the message is encrypted
  ///
  /// [localEcho] - the local row this send belongs to (media, voice note,
  ///   document, location, contact). When that row was composed inside a
  ///   thread it carries `threadRootId` / `parentMessageId` /
  ///   `showInConversation`, and this method posts a **thread reply** instead
  ///   of a channel message. Channel sends pass `null` (or a plain row) and
  ///   behave exactly as before.
  ///
  /// Note: This method requires `sendBroadcastMessage` to be available through
  /// send_message_broadcast mixin on the controller.
  Future<void> sendMessage({
    required int messageType,
    required String deviceId,
    required String conversationId,
    required String body,
    required int createdAt,
    required String notificationBody,
    required String notificationTitle,
    required String customType,
    String? parentMessageId,
    IsmChatMetaData? metaData,
    List<Map<String, dynamic>>? mentionedUsers,
    List<Map<String, dynamic>>? attachments,
    bool isBroadcast = false,
    bool sendPushNotification = true,
    bool encrypted = false,
    List<String>? searchableTags,
    IsmChatMessageModel? localEcho,
  }) async {
    // Thread fields are read off the echo, never off the ambient target, so a
    // target that changes mid-upload cannot relabel a message already in
    // flight. All three are the pre-threading values for a channel send.
    // Media captions carry their @mentions on the echo (see
    // captionMentionedUsers); send them when the caller passed none.
    mentionedUsers ??= _mentionMapsFromEcho(localEcho);
    final isThreadSend = IsmChatThreadCoordinator.isThreadReply(localEcho);
    final threadShowInConversation =
        isThreadSend ? localEcho!.showInConversation ?? false : true;
    final threadParentMessageId =
        isThreadSend ? localEcho!.parentMessageId : parentMessageId;
    final threadMessageType = isThreadSend
        ? IsmChatMessageType.threadReply.value
        : messageType;
    // Same as local MQTT notifications: conversationTitle, else full name.
    notificationTitle = IsmChatUtility.resolveSendNotificationTitle(
      conversation: _controller.conversation,
      conversationId: conversationId,
      senderDetails: _controller.conversationController.userDetails ??
          _controller.currentUser,
      senderUserName: notificationTitle,
    );
    // Backend uses notificationBody for FCM — never send ciphertext.
    if (encrypted) {
      notificationBody = IsmChatUtility.resolveEncryptedNotificationBody(
        notificationBody: notificationBody,
        body: body,
        conversationId: conversationId,
      );
    }
    notificationBody = IsmChatConfig.notificationBody?.call(notificationBody,
            IsmChatCustomMessageType.fromString(customType)) ??
        notificationBody;
    if (IsmChatConfig.sendPaidWalletMessage?.call(
            IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
            _controller.conversation,
            IsmChatCustomMessageType.fromString(customType)) ??
        false) {
      final messageMetaData = metaData?.toMap() ?? {};
      if (IsmChatConfig.paidWalletModel?.customType != null) {
        final customType = await IsmChatConfig.paidWalletModel?.customType
                ?.call(_controller.conversation) ??
            {};
        messageMetaData['customType'] = customType;
      }
      final response = await _controller.commonController.sendPaidWalletMessage(
        showInConversation: threadShowInConversation,
        messageType: threadMessageType,
        encrypted: encrypted,
        deviceId: deviceId,
        conversationId: conversationId,
        body: body,
        notificationBody: notificationBody,
        notificationTitle: notificationTitle,
        attachments: attachments,
        customType: customType,
        events: {
          'updateUnreadCount': true,
          'sendPushNotification': sendPushNotification
        },
        mentionedUsers: mentionedUsers,
        metaData: messageMetaData,
        parentMessageId: threadParentMessageId,
        createdAt: createdAt,
      );
      if (response.$1) {
        _controller.didReactedLast = false;
        await _controller.getMessagesFromDB(conversationId);
        if (kIsWeb &&
            IsmChatResponsive.isWeb(
                IsmChatConfig.kNavigatorKey.currentContext ??
                    IsmChatConfig.context)) {
          await _controller.conversationController.getConversationsFromDB();
        }
      }
      IsmChatConfig.paidWalletMessageApiResponse?.call(
        response.$2,
        IsmChatConfig.paidWalletModel?.apiUrl ?? '',
      );
    } else if (_controller.conversation?.customType !=
        IsmChatStrings.broadcast) {
      final isMessageSent = await _controller.commonController.sendMessage(
        showInConversation: threadShowInConversation,
        encrypted: encrypted,
        events: {
          'updateUnreadCount': true,
          'sendPushNotification': sendPushNotification
        },
        attachments: attachments,
        mentionedUsers: mentionedUsers,
        metaData: metaData,
        messageType: threadMessageType,
        customType: customType,
        parentMessageId: threadParentMessageId,
        deviceId: deviceId,
        conversationId: conversationId,
        notificationBody: notificationBody,
        notificationTitle: notificationTitle,
        body: body,
        createdAt: createdAt,
        isBroadcast: isBroadcast,
        searchableTags: searchableTags,
      );
      if (isMessageSent && !isBroadcast) {
        _controller.didReactedLast = false;
        if (_controller.activeBatchMediaUploads == 0) {
          await _controller.getMessagesFromDB(conversationId);
          if (kIsWeb &&
              IsmChatResponsive.isWeb(
                  IsmChatConfig.kNavigatorKey.currentContext ??
                      IsmChatConfig.context)) {
            await _controller.conversationController.getConversationsFromDB();
          }
        }
      }
    } else {
      // Note: sendBroadcastMessage is provided by send_message_broadcast mixin
      await _controller.sendBroadcastMessage(
        groupcastId: conversationId,
        messageType: messageType,
        deviceId: deviceId,
        body: body,
        notificationBody: notificationBody,
        notificationTitle: notificationTitle,
        attachments: attachments,
        customType: customType,
        metaData: metaData,
        searchableTags: [notificationBody],
        createdAt: createdAt,
        mentionedUsers: mentionedUsers,
        parentMessageId: parentMessageId,
        sendPushNotification: sendPushNotification,
        encrypted: encrypted,
      );
    }
  }

  /// Stops a send whose conversation could not be created, and tells the
  /// user. Returns `true` when the caller must abort.
  ///
  /// [createConversation] returns `''` when the first message to someone is
  /// sent offline (or the create API fails). Rows are stored and queued per
  /// conversation id, so going on showed the bubble and cleared the composer
  /// while the message was never saved, queued or sent. Call this right after
  /// every [createConversation].
  bool _abortSendWithoutConversation(String conversationId) {
    if (conversationId.isNotEmpty) return false;
    _controller.isMessageSent = false;
    IsmChatLog.error('Send aborted: the conversation could not be created');
    IsmChatUtility.showToast(IsmChatStrings.errorGeneric);
    return true;
  }

  /// Wire `mentionedUsers` (`userId` / `wordCount` / `order`) from
  /// [localEcho], or `null` when it has none.
  List<Map<String, dynamic>>? _mentionMapsFromEcho(
    IsmChatMessageModel? localEcho,
  ) {
    final users = localEcho?.mentionedUsers;
    if (users == null || users.isEmpty) return null;
    return users
        .map(
          (e) => MentionModel(
            userId: e.userId,
            wordCount: e.wordCount ?? 0,
            order: e.order ?? 0,
          ).toMap(),
        )
        .toList();
  }

  /// Shared text-send path used by the default composer and host-app UI.
  ///
  /// Optional [text] is written into `chatInputController` first. Returns
  /// `false` when blocked, empty, already sending, or disallowed.
  ///
  /// **Reuse:** this is the only text-send gate. Send-button, Enter-key, and
  /// `IsmChat.i.sendComposerText` all land here so host filters in
  /// [MessageAllowedConfig.onBeforeSendMessage] (or legacy `isMessgeAllowed`)
  /// run once. Do not call [sendTextMessage] from a composer without going
  /// through this method.
  Future<bool> trySendTextFromComposer({String? text}) async {
    if (text != null) {
      _controller.chatInputController.text = text;
    }
    if (_controller.isEditing) {
      return _controller.trySubmitEditFromComposer(text: text);
    }
    if (!(_controller.conversation?.isChattingAllowed == true) ||
        _controller.conversation?.isBlockedByMe == true) {
      _controller.showDialogCheckBlockUnBlock();
      return false;
    }
    final body = _controller.chatInputController.text.trim();
    if (body.isEmpty || _controller.isMessageSent) {
      return false;
    }
    final customType = _controller.isreplying
        ? IsmChatCustomMessageType.reply
        : IsmChatCustomMessageType.text;
    // Snapshot config before await — host may swap messageAllowedConfig mid-send.
    final allowedConfig =
        IsmChatProperties.chatPageProperties.messageAllowedConfig;
    final decision = await allowedConfig.resolveOutboundSendDecision(
      context: IsmChatConfig.kNavigatorKey.currentContext ??
          IsmChatConfig.context,
      conversation: _controller.conversation,
      customType: customType,
      messageText: body,
    );

    if (decision.shouldBlock) {
      allowedConfig?.notifyMessageSendBlocked(
        decision: decision,
        body: body,
        conversation: _controller.conversation,
        customType: customType,
      );
      return false;
    }

    await _controller.getMentionedUserList(body);
    if (_controller.chatInputController.text.trim().isEmpty ||
        _controller.isMessageSent) {
      return false;
    }
    _controller
      ..isMessageSent = true
      ..sendTextMessage(
        conversationId: _controller.conversation?.conversationId ?? '',
        userId: _controller.conversation?.opponentDetails?.userId ?? '',
        keepLocalOnly: decision.shouldKeepLocal,
        localBlockReason: decision.reason,
      );
    return true;
  }

  /// Sends a text message.
  ///
  /// [conversationId] - ID of the conversation
  /// [userId] - ID of the user
  /// [pushNotifications] - Whether to send push notifications
  /// [keepLocalOnly] - When true (host safety filter), the bubble is shown and
  ///   saved to the main DB with [IsmChatMessageModel.isInvalidMessage], but
  ///   the send API is never called and the message is not put in pending.
  /// [localBlockReason] - Optional reason forwarded to
  ///   [MessageAllowedConfig.onMessageSendBlocked] for host logging.
  ///
  /// Note: This method requires `createConversation` and `sendMessage`
  /// to be available on the controller.
  void sendTextMessage({
    required String conversationId,
    required String userId,
    bool pushNotifications = true,
    bool keepLocalOnly = false,
    String? localBlockReason,
  }) async {
    conversationId = await _controller.createConversation(
        conversationId: conversationId, userId: userId);
    // The typed text is still in the composer, so the user can retry.
    if (_abortSendWithoutConversation(conversationId)) return;
    final sentAt = DateTime.now().millisecondsSinceEpoch;

    // Original text for backend / FCM; masked text for local UI + DB when enabled.
    final originalBody = _controller.chatInputController.text.trim();
    final maskingEnabled = IsmChatConfig.maskSensitiveContent;
    final displayBody = IsmChatSensitiveContentMasker.applyIfEnabled(
      originalBody,
      enabled: maskingEnabled,
    );

    var textMessage = IsmChatMessageModel(
      body: displayBody,
      conversationId: conversationId,
      senderInfo: _controller.currentUser,
      customType: _controller.isreplying
          ? IsmChatCustomMessageType.reply
          : IsmChatCustomMessageType.text,
      deliveredToAll: false,
      deviceId: IsmChatConfig.communicationConfig.projectConfig.deviceId,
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
      // Local-only blocked sends reuse the same failed-send UI (error icon).
      isInvalidMessage: keepLocalOnly,
      metaData: () {
        final meta = IsmChatMetaData(
          messageSentAt: sentAt,
          isOnelyEmoji: IsmChatUtility.isOnlyEmoji(originalBody),
          // Host safety filter metadata (phishing keepLocal, etc.).
          customMetaData: keepLocalOnly
              ? {
                  'localSendBlocked': true,
                  if (localBlockReason != null)
                    'localSendBlockReason': localBlockReason,
                }
              : null,
          replyMessage: _controller.isreplying
              ? IsmChatReplyMessageModel(
                  forMessageType: IsmChatCustomMessageType.text,
                  parentMessageAttachmentUrl:
                      _controller.getParentMessageUrl(_controller.replayMessage),
                  parentMessageAttachmentDuration:
                      _controller.replayMessage?.metaData?.duration?.inSeconds,
                  parentMessageMessageType:
                      _controller.replayMessage?.customType,
                  parentMessageInitiator: _controller.replayMessage?.sentByMe,
                  parentMessageBody:
                      _controller.getMessageBody(_controller.replayMessage),
                  parentMessageUserId:
                      _controller.replayMessage?.senderInfo?.userId,
                  parentMessageUserName:
                      _controller.replayMessage?.senderInfo?.userName ?? '',
                )
              : null,
        );
        // Keep original only on device for pending retry; stripped before API.
        // Not needed for keepLocalOnly (never sent to API).
        if (!keepLocalOnly &&
            maskingEnabled &&
            originalBody != displayBody) {
          return IsmChatSensitiveContentMasker.attachLocalUnmasked(
            meta: meta,
            originalBody: originalBody,
          );
        }
        return meta;
      }(),
      mentionedUsers: mentionedUserDetailsFor(
        _controller.userMentionedList,
        _controller.mentionableMembers,
      ),
    );
    _controller.messages.add(textMessage);
    unawaited(_controller.scrollDown());
    _controller.isreplying = false;
    _controller.chatInputController.clear();
    _controller.isMessageSent = false;

    // keepLocalOnly: persist on main only (never pending → never API retry).
    if (keepLocalOnly) {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(textMessage, IsmChatDbBox.main);
        _controller.updateLastMessagOnCurrentTime(textMessage);
      }
      IsmChatProperties.chatPageProperties.messageAllowedConfig
          ?.notifyMessageSendBlocked(
        decision: IsmChatMessageSendDecision.keepLocal(reason: localBlockReason),
        message: textMessage,
      );
      return;
    }

    // Held before the pending save, so a flush cannot send it as well.
    final releaseSend =
        IsmChatInFlightSends.hold(textMessage.conversationId, sentAt);
    try {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(textMessage, IsmChatDbBox.pending);
        _controller.updateLastMessagOnCurrentTime(textMessage);
      }

      if ([
        IsmChatCustomMessageType.image,
        IsmChatCustomMessageType.video
      ].contains(textMessage.metaData?.replyMessage?.parentMessageMessageType)) {}

      if (textMessage.metaData?.replyMessage != null) {
        final replyMessage = textMessage.metaData?.replyMessage;
        final isImageReply = replyMessage?.parentMessageMessageType ==
            IsmChatCustomMessageType.image;
        final isVideoReply = replyMessage?.parentMessageMessageType ==
            IsmChatCustomMessageType.video;
        if (isImageReply || isVideoReply) {
          Uint8List? bytes;
          String? parentMessageAttachmentUrl;
          final isForceValidUrl =
              replyMessage?.parentMessageAttachmentUrl?.isForceValidUrl ?? false;

          if (isForceValidUrl == false) {
            if (isImageReply) {
              if ((replyMessage?.parentMessageAttachmentUrl ?? '')
                  .startsWith('blob')) {
                bytes = await IsmChatBlob.blobUrlToBytes(
                    replyMessage?.parentMessageAttachmentUrl ?? '');
              } else {
                bytes = await File(replyMessage?.parentMessageAttachmentUrl ?? '')
                    .readAsBytes();
              }
            } else if (isVideoReply) {
              bytes = (replyMessage?.parentMessageAttachmentUrl ?? '')
                  .strigToUnit8List;
            }
            final parentOutcome = await _controller.commonController
                .postMediaUrlWithSameNameHandling(
              conversationId: textMessage.conversationId ?? '',
              nameWithExtension:
                  _controller.replayMessage?.attachments?.first.name ?? '',
              mediaType: IsmChatMediaType.image.value,
              mediaId: sentAt.toString(),
              bytes: bytes ?? Uint8List(0),
              isLoading: false,
            );
            parentMessageAttachmentUrl = parentOutcome?.presigned?.mediaUrl;
          } else {
            parentMessageAttachmentUrl = replyMessage?.parentMessageAttachmentUrl;
          }

          textMessage.metaData = textMessage.metaData?.copyWith(
            replyMessage: replyMessage?.copyWith(
              parentMessageAttachmentUrl: parentMessageAttachmentUrl,
            ),
          );
        }
      }
      final encrypted = IsmChatConfig.messageEncrypted ?? false;
      // Backend always gets the original (unmasked) plaintext / ciphertext.
      final apiPlainBody = IsmChatSensitiveContentMasker.resolveApiBody(
        storedBody: textMessage.body,
        metaData: textMessage.metaData,
      );
      var body = encrypted
          ? IsmChatUtility.encryptMessage(
              apiPlainBody,
              conversationId,
            )
          : apiPlainBody;
      final notificationTitle =
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '';
      // FCM preview: plaintext truncated when encrypted; full original otherwise.
      final notificationBody = encrypted
          ? IsmChatUtility.truncateNotificationBody(apiPlainBody)
          : apiPlainBody;
      await _controller.sendMessage(
        isBroadcast: _controller.isBroadcast,
        metaData: IsmChatSensitiveContentMasker.stripLocalUnmaskedFromMeta(
          textMessage.metaData,
        ),
        deviceId: textMessage.deviceId ?? '',
        body: body,
        customType: textMessage.customType?.value ?? '',
        createdAt: sentAt,
        parentMessageId: textMessage.parentMessageId,
        conversationId: textMessage.conversationId ?? '',
        messageType: textMessage.messageType?.value ?? 0,
        notificationBody: notificationBody,
        notificationTitle: notificationTitle,
        mentionedUsers:
            _controller.userMentionedList.map((e) => e.toMap()).toList(),
        sendPushNotification: pushNotifications,
        encrypted: encrypted,
      );
    } finally {
      releaseSend();
    }
  }

  /// Sends an "about text" message.
  ///
  /// [conversationId] - ID of the conversation
  /// [userId] - ID of the user
  /// [outSideMessage] - The outside message to send
  /// [pushNotifications] - Whether to send push notifications
  ///
  /// Note: This method requires `sendMessage` to be available on the controller.
  void sendAboutTextMessage({
    required String conversationId,
    required String userId,
    required OutSideMessage? outSideMessage,
    bool pushNotifications = true,
  }) async {
    // Existence check only: decoding the stored conversation (every cached
    // message) is not needed here.
    final existsLocally =
        await IsmChatConfig.dbWrapper?.hasConversation(conversationId) ?? false;
    if (!existsLocally && !_controller.isBroadcast) {
      final created = await _controller.commonController.createConversation(
        conversation: _controller.conversation!,
        isGroup: _controller.conversation?.isGroup ?? false,
        userId: [userId],
        metaData: _controller.conversation?.metaData,
        searchableTags: [
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '',
          _controller.conversation?.chatName ?? ''
        ],
      );
      // On failure keep the open conversation: assigning the null result
      // emptied the chat page, and the message was dropped anyway.
      final createdId = created?.conversationId ?? '';
      if (_abortSendWithoutConversation(createdId)) return;
      _controller.conversation = created;
      conversationId = createdId;
      unawaited(
        _controller.getConverstaionDetails(),
      );
    }
    final sentAt = DateTime.now().millisecondsSinceEpoch;
    final aboutTextMessage = IsmChatMessageModel(
      body: outSideMessage?.messageFromOutSide ?? '',
      conversationId: conversationId,
      senderInfo: _controller.currentUser,
      customType: _controller.isreplying
          ? IsmChatCustomMessageType.reply
          : IsmChatCustomMessageType.aboutText,
      deliveredToAll: false,
      deviceId: IsmChatConfig.communicationConfig.projectConfig.deviceId,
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
      metaData: IsmChatMetaData(
        messageSentAt: sentAt,
        aboutText: outSideMessage?.aboutText,
        caption: outSideMessage?.caption,
        replyMessage: _controller.isreplying
            ? IsmChatReplyMessageModel(
                forMessageType: IsmChatCustomMessageType.aboutText,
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
    _controller.messages.add(aboutTextMessage);
    unawaited(_controller.scrollDown());
    _controller.isreplying = false;
    // Held before the pending save, so a flush cannot send it as well.
    final releaseSend =
        IsmChatInFlightSends.hold(aboutTextMessage.conversationId, sentAt);
    try {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(aboutTextMessage, IsmChatDbBox.pending);
        _controller.updateLastMessagOnCurrentTime(aboutTextMessage);
      }
      final notificationTitle =
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '';
      await _controller.sendMessage(
        isBroadcast: _controller.isBroadcast,
        metaData: aboutTextMessage.metaData,
        deviceId: aboutTextMessage.deviceId ?? '',
        body: aboutTextMessage.body,
        customType: aboutTextMessage.customType?.value ?? '',
        createdAt: sentAt,
        parentMessageId: aboutTextMessage.parentMessageId,
        conversationId: aboutTextMessage.conversationId ?? '',
        messageType: aboutTextMessage.messageType?.value ?? 0,
        notificationBody: aboutTextMessage.body,
        notificationTitle: notificationTitle,
        sendPushNotification: pushNotifications,
      );
    } finally {
      releaseSend();
    }
  }

  /// Creates or retrieves a conversation.
  ///
  /// [conversationId] - ID of the conversation (may be empty for new conversations)
  /// [userId] - ID of the user
  ///
  /// Returns the conversation ID (existing or newly created). Returns an empty
  /// string when creation fails — callers must abort send rather than reuse the
  /// inbound / stale id.
  ///
  /// Note: This method requires `createBroadcastConversation` to be available
  /// through send_message_broadcast mixin on the controller.
  Future<String> createConversation({
    required String conversationId,
    String? userId,
  }) async {
    // Existence check only: decoding the stored conversation (every cached
    // message) here delayed the outgoing bubble on long chats.
    final existsLocally =
        await IsmChatConfig.dbWrapper?.hasConversation(conversationId) ??
            false;
    final isBroadcastConversation = _controller.isBroadcast ||
        _controller.conversation?.customType == IsmChatStrings.broadcast;

    // Ensure isBroadcast flag is set if conversation is a broadcast
    if (!_controller.isBroadcast && isBroadcastConversation) {
      _controller.isBroadcast = true;
    }

    if (!existsLocally && !isBroadcastConversation) {
      final existingConversation = _controller.conversation;
      if (existingConversation == null) {
        IsmChatLog.error(
          'createConversation failed: chat page conversation is null',
        );
        return '';
      }
      if (existingConversation.isSelfChat) {
        if (!IsmChatProperties.conversationProperties.enableSelfChat) {
          return '';
        }
        final created = await _controller.commonController.createSelfChat(
          isLoading: false,
        );
        final createdId = created?.conversationId ?? '';
        if (created == null || createdId.isEmpty) {
          IsmChatLog.error(
            'createConversation failed: self chat API returned no conversation id',
          );
          return '';
        }
        _controller.conversation = created;
        conversationId = createdId;
        IsmChatConfig.onConversationCreated?.call(
          IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
          _controller.conversation,
        );
        unawaited(
          _controller.getConverstaionDetails(),
        );
        return conversationId;
      }
      final created = await _controller.commonController.createConversation(
        conversation: existingConversation,
        isGroup: existingConversation.isGroup ?? false,
        userId: [userId ?? ''],
        metaData: existingConversation.metaData,
        searchableTags: [
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '',
          existingConversation.chatName ?? ''
        ],
      );
      final createdId = created?.conversationId ?? '';
      if (created == null || createdId.isEmpty) {
        IsmChatLog.error(
          'createConversation failed: API returned no conversation id',
        );
        return '';
      }
      _controller.conversation = created;
      conversationId = createdId;
      IsmChatConfig.onConversationCreated?.call(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
        _controller.conversation,
      );
      unawaited(
        _controller.getConverstaionDetails(),
      );
    } else if (isBroadcastConversation) {
      // Check if conversation already has a conversationId (existing broadcast)
      final existingConversationId = _controller.conversation?.conversationId;

      // Only create new broadcast if:
      // 1. The conversationId parameter is empty AND
      // 2. The conversation object doesn't have a conversationId AND
      // 3. The conversation is not found in local database
      if (conversationId.isEmpty &&
          (existingConversationId == null || existingConversationId.isEmpty) &&
          !existsLocally) {
        // Note: createBroadcastConversation is provided by send_message_broadcast mixin
        conversationId = await _controller.createBroadcastConversation(
              groupcastImageUrl:
                  'https://png.pngtree.com/element_our/20190528/ourmid/pngtree-speaker-broadcast-icon-image_1144351.jpg',
              groupcastTitle: IsmChatStrings.defaultString,
              customType: 'broadcast',
              membersId: _controller.conversation?.members
                      ?.map((e) => e.userId)
                      .toList() ??
                  [],
              metaData: {
                'membersDetail': _controller.conversation?.members
                        ?.map((e) => {
                              'memberName': e.userName,
                              'memberId': e.userId,
                            })
                        .toList() ??
                    []
              },
              searchableTags: [
                IsmChatConfig.communicationConfig.userConfig.userName ??
                    _controller.conversationController.userDetails?.userName ??
                    '',
                _controller.conversation?.chatName ?? ''
              ],
            ) ??
            '';
        _controller.conversation =
            _controller.conversation?.copyWith(conversationId: conversationId);
      } else {
        // Use existing conversationId from conversation object if available
        conversationId = existingConversationId ?? conversationId;
        // Update conversation with the correct conversationId if it wasn't set
        if (conversationId.isNotEmpty &&
            (_controller.conversation?.conversationId?.isEmpty ?? true)) {
          _controller.conversation = _controller.conversation
              ?.copyWith(conversationId: conversationId);
        }
      }
    }
    return conversationId;
  }
}
