part of '../chat_conversations_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// Pending messages mixin for IsmChatConversationsController.
///
/// This mixin contains methods related to sending pending messages that were
/// stored locally when the device was offline.
mixin IsmChatConversationsPendingMessagesMixin on GetxController {
  /// Gets the controller instance.
  IsmChatConversationsController get _controller =>
      this as IsmChatConversationsController;

  /// Attachment types whose bytes must be uploaded before the message is sent.
  static const Set<IsmChatMediaType> _uploadableAttachmentTypes = {
    IsmChatMediaType.image,
    IsmChatMediaType.video,
    IsmChatMediaType.audio,
    IsmChatMediaType.file,
    IsmChatMediaType.gif,
    IsmChatMediaType.sticker,
  };

  /// Sends any pending messages stored in the local database.
  ///
  /// `conversationId`: The ID of the conversation to send pending messages for.
  Future<void> sendPendingMessgae({String conversationId = ''}) async {
    var messages = IsmChatMessages.from({});

    if (conversationId.isEmpty) {
      final pendingMessages =
          await IsmChatConfig.dbWrapper?.getAllPendingMessages();

      messages.addAll(pendingMessages ?? {});
    } else {
      messages = await IsmChatConfig.dbWrapper
              ?.getMessage(conversationId, IsmChatDbBox.pending) ??
          {};
    }
    if (messages.isEmpty) {
      return;
    }
    final senderUserName =
        IsmChatConfig.communicationConfig.userConfig.userName ??
            _controller.userDetails?.userName ??
            '';

    for (final x in messages.values) {
      // Skip rows that a live send or another flush is sending: a reconnect
      // fires several events, and a live row is pending until it is posted.
      final claimed = IsmChatInFlightSends.tryClaim(
        x.conversationId,
        x.sentAt,
        onReleased: () => _flushAfterLiveSend(x.conversationId ?? ''),
      );
      if (!claimed) {
        continue;
      }
      try {
        // The list above is a snapshot. Another flush may have sent this row
        // while earlier rows were uploading.
        final stillPending = await IsmChatConfig.dbWrapper
            ?.getMessage(x.conversationId ?? '', IsmChatDbBox.pending);
        if (stillPending?.containsKey('${x.sentAt}') != true) {
          continue;
        }
        await _retryPendingMessage(
          x,
          senderUserName: senderUserName,
        );
      } catch (e, st) {
        // One bad row (missing file, bad bytes) must not block the rest.
        IsmChatLog.error(e, st);
      } finally {
        IsmChatInFlightSends.releaseClaim(x.conversationId, x.sentAt);
      }
    }
  }

  /// Runs the flush that skipped a row of [conversationId] during its live
  /// send. Does nothing when that send succeeded: the row is gone by then.
  void _flushAfterLiveSend(String conversationId) {
    if (conversationId.isEmpty || _controller.isClosed) return;
    unawaited(
      sendPendingMessgae(conversationId: conversationId)
          .catchError((Object e, StackTrace st) {
        IsmChatLog.error('Flushing pending messages failed: $e', st);
      }),
    );
  }

  Future<void> _retryPendingMessage(
    IsmChatMessageModel x, {
    required String senderUserName,
  }) async {
    final conversation = _controller.getConversation(x.conversationId ?? '') ??
        await IsmChatConfig.dbWrapper?.getConversation(x.conversationId ?? '');
    final notificationTitle = IsmChatUtility.resolveSendNotificationTitle(
      conversation: conversation,
      conversationId: x.conversationId,
      senderDetails: _controller.userDetails,
      senderUserName: senderUserName,
    );

    final resolved = await _resolvePendingAttachments(x);
    if (!resolved.ok) {
      // Leave the row pending so the next reconnect or chat open retries it.
      // Sending now would deliver only the caption or the "Image" label.
      return;
    }
    final attachments = resolved.attachments;
    final singleAttachmentType =
        (attachments?.length == 1) ? x.attachments?.first.attachmentType : null;

    final isMessageSent = await _controller.commonController.sendMessage(
      // Slack-style threads: a queued thread reply must be retried as a
      // thread reply. Stored rows default to `true`, so channel messages
      // keep the exact behaviour they had before threading existed.
      showInConversation: x.showInConversation ?? true,
      encrypted: x.customType == IsmChatCustomMessageType.text
          ? (IsmChatConfig.messageEncrypted ?? false)
          : false,
      events: {'updateUnreadCount': true, 'sendPushNotification': true},
      attachments: attachments,
      searchableTags: _pendingGifStickerSearchableTags(
        x,
        singleAttachmentType,
      ),
      mentionedUsers: x.mentionedUsers?.map((e) => e.toMap()).toList(),
      metaData: IsmChatSensitiveContentMasker.stripLocalUnmaskedFromMeta(
        x.metaData,
      ),
      messageType: x.messageType?.value ?? 0,
      customType: _pendingOutgoingCustomType(x),
      parentMessageId: x.parentMessageId,
      deviceId: x.deviceId ?? '',
      conversationId: x.conversationId ?? '',
      notificationBody: () {
        final apiPlain = IsmChatSensitiveContentMasker.resolveApiBody(
          storedBody: x.body,
          metaData: x.metaData,
        );
        final encrypted = x.customType == IsmChatCustomMessageType.text &&
            (IsmChatConfig.messageEncrypted ?? false);
        return encrypted
            ? IsmChatUtility.truncateNotificationBody(apiPlain)
            : apiPlain;
      }(),
      notificationTitle: notificationTitle,
      body: () {
        final apiPlain = IsmChatSensitiveContentMasker.resolveApiBody(
          storedBody: x.body,
          metaData: x.metaData,
        );
        final encrypted = x.customType == IsmChatCustomMessageType.text &&
            (IsmChatConfig.messageEncrypted ?? false);
        return encrypted
            ? IsmChatUtility.encryptMessage(
                apiPlain,
                x.conversationId ?? '',
              )
            : apiPlain;
      }(),
      createdAt: x.sentAt,
      // Broadcast sends are never queued (every pending save is skipped for
      // broadcasts). Reading the flag from the open chat page sent another
      // chat's row down the broadcast branch while a broadcast was open: the
      // row never left the pending box and was sent again on every flush.
      isBroadcast: false,
    );
    if (isMessageSent && IsmChatUtility.chatPageControllerRegistered) {
      final controller = IsmChatUtility.chatPageController;
      if (!controller.isBroadcast) {
        controller.didReactedLast = false;
        // Always reload the message's conversation — the flush param is
        // often '' (app init / all-chats flush) and would no-op the UI.
        await controller.getMessagesFromDB(x.conversationId ?? '');
      }
    } else if (isMessageSent) {
      await _controller.getChatConversations();
    }
  }

  /// Builds the outgoing attachments for a pending row.
  ///
  /// Every attachment that still points at local bytes is presigned and
  /// uploaded; remote ones (location, story, Giphy) go out unchanged. This
  /// covers single media, replies with media, and `AttachmentMessage:Multiple`.
  /// `ok` is false when any upload fails: the caller must not send then.
  Future<({bool ok, List<Map<String, dynamic>>? attachments})>
      _resolvePendingAttachments(IsmChatMessageModel message) async {
    final local = message.attachments ?? const <AttachmentModel>[];
    if (local.isEmpty) {
      return (ok: true, attachments: null);
    }
    final isMultiple =
        message.customType == IsmChatCustomMessageType.multipleAttachments;
    final outgoing = <Map<String, dynamic>>[];
    for (final attachment in local) {
      final type = attachment.attachmentType;
      final source = attachment.mediaUrl?.trim() ?? '';
      if (type == null ||
          !_uploadableAttachmentTypes.contains(type) ||
          source.isForceValidUrl) {
        outgoing.add(attachment.toOutgoingMap());
        continue;
      }
      final uploaded = await _uploadPendingAttachment(
        conversationId: message.conversationId ?? '',
        attachment: attachment,
        type: type,
        isMultiple: isMultiple,
      );
      if (uploaded == null) {
        return (ok: false, attachments: null);
      }
      outgoing.add(uploaded);
    }
    return (ok: true, attachments: outgoing);
  }

  /// Presign + upload for one local attachment, with the same steps the
  /// chat page uses on a live send (video also uploads its thumbnail).
  Future<Map<String, dynamic>?> _uploadPendingAttachment({
    required String conversationId,
    required AttachmentModel attachment,
    required IsmChatMediaType type,
    required bool isMultiple,
  }) async {
    // The durable copy is streamed; stored bytes are the fallback (web).
    final body = await IsmChatUploadBody.file(
          await IsmChatPendingMediaStore.resolveLocalPath(attachment.mediaUrl),
        ) ??
        await _pendingAttachmentBytes(
          attachment.mediaUrl,
          stored: attachment.bytes,
        ).then(
          (bytes) => bytes.isEmpty ? null : IsmChatUploadBody.bytes(bytes),
        );
    if (body == null) {
      IsmChatLog.error(
        'sendPendingMessgae: no local bytes for ${attachment.name}; '
        'keeping message pending',
      );
      return null;
    }
    final clientMediaId = attachment.mediaId ?? '';
    final outcome =
        await _controller.commonController.postMediaUrlWithSameNameHandling(
      conversationId: conversationId,
      nameWithExtension: attachment.name ?? '',
      // GIFs and stickers presign as images, same as the live send.
      mediaType: type.usesGifStickerSchema
          ? IsmChatMediaType.image.value
          : type.value,
      mediaId: clientMediaId,
      body: body,
      isLoading: false,
    );
    if (outcome == null || outcome.cancelled) {
      return null;
    }
    final presigned = outcome.presigned;
    final mediaUrl = presigned?.mediaUrl ?? '';
    final mediaId =
        outcome.resolveOutgoingMediaId(clientMediaId: clientMediaId) ?? '';
    if (mediaUrl.isEmpty || mediaId.isEmpty) {
      return null;
    }

    var thumbnailUrl = mediaUrl;
    if (type == IsmChatMediaType.video) {
      final reshareThumb = presigned?.thumbnailUrl ?? '';
      if (outcome.isReshareExistingFile && reshareThumb.isNotEmpty) {
        thumbnailUrl = reshareThumb;
      } else {
        final thumbBytes = await _pendingAttachmentBytes(
          attachment.thumbnailUrl,
        );
        if (thumbBytes.isNotEmpty) {
          final thumbOutcome = await _controller.commonController
              .postMediaUrlWithSameNameHandling(
            conversationId: conversationId,
            nameWithExtension: '$clientMediaId.png',
            mediaType: IsmChatMediaType.image.value,
            mediaId: clientMediaId,
            bytes: thumbBytes,
            isLoading: false,
            isUpdateThumbnail: true,
          );
          if (thumbOutcome == null || thumbOutcome.cancelled) {
            return null;
          }
          final uploadedThumb = thumbOutcome.presigned?.thumbnailUrl ?? '';
          if (uploadedThumb.isNotEmpty) {
            thumbnailUrl = uploadedThumb;
          }
        }
      }
    }

    return AttachmentModel(
      thumbnailUrl: thumbnailUrl,
      size: attachment.size,
      name: attachment.name,
      mimeType: attachment.mimeType,
      mediaUrl: mediaUrl,
      mediaId: mediaId,
      extension: attachment.extension,
      attachmentType: type,
      // Matches the live send: the grid uses the thumbnail, single uses the file.
      stillUrl: isMultiple ? thumbnailUrl : mediaUrl,
      mediaWidth: attachment.mediaWidth,
      mediaHeight: attachment.mediaHeight,
      forceUpload: outcome.forceUploadOnMessage ? true : null,
    ).toOutgoingMap();
  }

  /// Bytes for a pending attachment, from whatever the row kept.
  ///
  /// Delegates to [IsmChatPendingMediaStore.bytesFromSource] so live send and
  /// offline retry share one path/bytes resolver (durable app copies, web
  /// byte strings, or in-row stored bytes).
  Future<Uint8List> _pendingAttachmentBytes(
    String? source, {
    Uint8List? stored,
  }) =>
      IsmChatPendingMediaStore.bytesFromSource(
        source: source,
        stored: stored,
      );

  /// Wire `customType`, same rules as the chat page's live send.
  ///
  /// Uses [IsmChatCustomMessageType.value] (`AttachmentMessage:Multiple`),
  /// never the Dart enum name: receivers map unknown names to text.
  String _pendingOutgoingCustomType(IsmChatMessageModel message) {
    if (message.messageType == IsmChatMessageType.reply) {
      return IsmChatCustomMessageType.reply.value;
    }
    if (message.customType != IsmChatCustomMessageType.multipleAttachments) {
      final type = message.attachments?.firstOrNull?.attachmentType;
      if (type != null && type.usesGifStickerSchema) {
        return type.attachmentMessageCustomType;
      }
    }
    return message.customType?.value ?? '';
  }

  List<String>? _pendingGifStickerSearchableTags(
    IsmChatMessageModel message,
    IsmChatMediaType? type,
  ) {
    final name = message.attachments?.firstOrNull?.name ?? '';
    if (type == IsmChatMediaType.gif) {
      return ['/@gif', name];
    }
    if (type == IsmChatMediaType.sticker) {
      return ['/@sticker', name];
    }
    return null;
  }
}
