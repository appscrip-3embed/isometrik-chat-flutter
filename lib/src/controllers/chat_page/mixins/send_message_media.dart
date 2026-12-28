part of '../chat_page_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// Mixin for handling media message sending (images, videos) in the chat page controller.
///
/// This mixin provides functionality for sending media messages including images and videos.
/// It depends on:
/// - `createConversation()` from send_message_core mixin
/// - `sendMessage()` from send_message_core mixin
/// - `ismPostMediaUrl()` (defined in this mixin)
mixin IsmChatPageSendMessageMediaMixin {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  /// API `conversationType` for message presign (`0` chat, `1` bulk).
  int get _messagePresignConversationType => _controller.isBroadcast ? 1 : 0;

  /// Validates and sends media files (mobile).
  void sendMedia() async {
    if (_controller.isProcessingMedia || _controller.webMedia.isEmpty) {
      return;
    }
    for (final media in _controller.webMedia) {
      final fileBytes = media.platformFile.size ?? 0;
      final allowed =
          await IsmChatStorageQuotaGuard.ensureAttachmentSizeAllowed(
        fileBytes: fileBytes,
      );
      if (!allowed) return;
    }
    // Same-name reshares add 0 bytes — do not block the batch before presign.
    IsmChatRoute.goBack<void>();
    sendPhotoAndVideo();
  }

  /// Validates and sends media files (web).
  void sendMediaWeb() async {
    if (_controller.isProcessingMedia || _controller.webMedia.isEmpty) {
      return;
    }
    _controller.showCloseLoaderForMoble();

    for (final media in _controller.webMedia) {
      final fileBytes = media.platformFile.size ?? 0;
      final allowed =
          await IsmChatStorageQuotaGuard.ensureAttachmentSizeAllowed(
        fileBytes: fileBytes,
      );
      if (!allowed) {
        _controller.showCloseLoaderForMoble(showLoader: false);
        return;
      }
    }
    _controller.showCloseLoaderForMoble(showLoader: false);
    sendPhotoAndVideoForWeb();
  }

  /// Sends photos and videos for web platform.
  void sendPhotoAndVideoForWeb() async {
    if (_controller.webMedia.isEmpty || _controller.isProcessingMedia) {
      return;
    }
    final mediaList = List<WebMediaModel>.from(_controller.webMedia);
    _controller.hideCaptionMentions();
    _controller.mediaProcessingGeneration++;
    _controller.isProcessingMedia = false;
    _controller.webMedia.clear();
    if (mediaList.isNotEmpty) {
      // Check if paid media handling is enabled and delegate
      Map<String, dynamic>? paidMediaMetaData;
      if (IsmChatProperties.chatPageProperties.enablePaidMediaHandling &&
          IsmChat.i.onPaidMediaSend != null) {
        final context =
            IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context;
        final result = await IsmChat.i.onPaidMediaSend!(
          context,
          _controller.conversation,
          mediaList,
        );
        if (result.handled) {
          _controller
            ..showCloseLoaderForMoble(showLoader: false)
            ..isCameraView = false;
          return;
        }
        paidMediaMetaData = result.metaData;
      }

      _controller.showCloseLoaderForMoble();

      await _sendMediaList(
        mediaList: mediaList,
        metaDataFromDelegate: paidMediaMetaData,
      );
      _controller
        ..showCloseLoaderForMoble(showLoader: false)
        ..isCameraView = false;
    }
  }

  /// Sends photos and videos for mobile platform.
  void sendPhotoAndVideo() async {
    if (_controller.webMedia.isEmpty || _controller.isProcessingMedia) {
      return;
    }
    final mediaList = List<WebMediaModel>.from(_controller.webMedia);
    _controller.hideCaptionMentions();
    _controller.mediaProcessingGeneration++;
    _controller.isProcessingMedia = false;
    _controller.webMedia.clear();
    if (mediaList.isNotEmpty) {
      // Check if paid media handling is enabled and delegate
      Map<String, dynamic>? paidMediaMetaData;
      if (IsmChatProperties.chatPageProperties.enablePaidMediaHandling &&
          IsmChat.i.onPaidMediaSend != null) {
        final context =
            IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context;
        final result = await IsmChat.i.onPaidMediaSend!(
          context,
          _controller.conversation,
          mediaList,
        );
        if (result.handled) {
          return;
        }
        paidMediaMetaData = result.metaData;
      }

      await _sendMediaList(
        mediaList: mediaList,
        metaDataFromDelegate: paidMediaMetaData,
      );
    }
  }

  /// Stages picked photos and videos, then uploads them.
  ///
  /// Web rule (`attachments.length === 1 ? customTypeFromMime : AttachmentMessage:Multiple`):
  /// two or more files are **one** message with `customType` `AttachmentMessage:Multiple`.
  /// Per-file type lives on each attachment (`mediaType` 0 image, 1 video). Do not split
  /// that batch into separate Image/Video messages — later changes should keep this helper.
  /// One file keeps Image, Video, or Gif. Replies stay one file per message because
  /// reply uses `AttachmentMessage:Reply`.
  Future<void> _sendMediaList({
    required List<WebMediaModel> mediaList,
    Map<String, dynamic>? metaDataFromDelegate,
  }) async {
    final conversationId = _controller.conversation?.conversationId ?? '';
    final userId = _controller.conversation?.opponentDetails?.userId ?? '';
    final resolvedConversationId = await _controller.createConversation(
      conversationId: conversationId,
      userId: userId,
    );
    if (_controller._abortSendWithoutConversation(resolvedConversationId)) {
      return;
    }

    if (mediaList.length > 1 && !_controller.isreplying) {
      await _sendMultipleMediaMessage(
        mediaList: mediaList,
        conversationId: resolvedConversationId,
        metaDataFromDelegate: metaDataFromDelegate,
      );
      return;
    }

    final batchSentAts = List.generate(
      mediaList.length,
      (_) => _controller.nextUniqueMediaSentAt(),
    );
    final batchMetaData = <String, dynamic>{
      ...?metaDataFromDelegate,
      'mediaBatchId': batchSentAts.first,
    };

    // Every row is saved as pending before the first upload starts, so all
    // of them are held from here. Each is released after its own upload.
    final releases = {
      for (final sentAt in batchSentAts)
        sentAt: IsmChatInFlightSends.hold(resolvedConversationId, sentAt),
    };
    try {
      final pendingUploads =
          <({int sentAt, Future<void> Function() upload})>[];
      int? lastSentAt;

      for (var i = 0; i < mediaList.length; i++) {
        final media = mediaList[i];
        final sentAt = batchSentAts[i];
        final mediaType = media.isVideo
            ? IsmChatCustomMessageType.video
            : IsmChatCustomMessageType.image;
        final isAllowed = await IsmChatProperties
            .chatPageProperties.messageAllowedConfig
            .shouldAllowOutboundSend(
          context:
              IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
          conversation: IsmChatUtility.chatPageController.conversation!,
          customType: mediaType,
          messageText: _controller.chatInputController.text.trim(),
        );
        if (!isAllowed) {
          continue;
        }
        lastSentAt = sentAt;

        if (media.isVideo) {
          await sendVideo(
            webMediaModel: media,
            conversationId: resolvedConversationId,
            userId: userId,
            metaDataFromDelegate: batchMetaData,
            preAssignedSentAt: sentAt,
            skipConversationCreate: true,
            deferUpload: true,
          );
          pendingUploads.add((
            sentAt: sentAt,
            upload: () => _completeDeferredVideoUpload(
              sentAt: sentAt,
              webMediaModel: media,
              conversationId: resolvedConversationId,
            ),
          ));
        } else if (_isGifExtension(media.platformFile.extension)) {
          await sendGif(
            conversationId: resolvedConversationId,
            userId: userId,
            webMediaModel: media,
            metaDataFromDelegate: batchMetaData,
            preAssignedSentAt: sentAt,
            skipConversationCreate: true,
            deferUpload: true,
          );
          pendingUploads.add((
            sentAt: sentAt,
            upload: () => _completeDeferredVisualUpload(
              sentAt: sentAt,
              webMediaModel: media,
              notificationBody: IsmChatStrings.sentGif,
            ),
          ));
        } else {
          await sendImage(
            conversationId: resolvedConversationId,
            userId: userId,
            webMediaModel: media,
            metaDataFromDelegate: batchMetaData,
            preAssignedSentAt: sentAt,
            skipConversationCreate: true,
            deferUpload: true,
          );
          pendingUploads.add((
            sentAt: sentAt,
            upload: () => _completeDeferredImageUpload(
              sentAt: sentAt,
              webMediaModel: media,
            ),
          ));
        }
      }

      _controller.isreplying = false;
      unawaited(_controller.scrollDown());

      // Every row above already showed its preview; save only the last one.
      final lastRow =
          lastSentAt == null ? null : _controller.localOutgoingRow(lastSentAt);
      if (lastRow != null && !_controller.isBroadcast) {
        _controller.updateLastMessagOnCurrentTime(lastRow);
      }

      _controller.activeBatchMediaUploads++;
      try {
        for (final (:sentAt, :upload) in pendingUploads) {
          await upload();
          releases[sentAt]?.call();
        }
      } finally {
        _controller.activeBatchMediaUploads--;
        if (_controller.activeBatchMediaUploads < 0) {
          _controller.activeBatchMediaUploads = 0;
        }
        if (_controller.activeBatchMediaUploads == 0) {
          await _controller.getMessagesFromDB(resolvedConversationId);
        }
      }
    } finally {
      for (final release in releases.values) {
        release();
      }
    }
  }

  /// One AttachmentMessage:Multiple for a photo/video/gif batch.
  ///
  /// Uploads each file with the same presign flow as ismPostMediaUrl, then
  /// calls sendMessage once. GIFs in the batch are images (mediaType 0);
  /// a single GIF still uses sendGif.
  Future<void> _sendMultipleMediaMessage({
    required List<WebMediaModel> mediaList,
    required String conversationId,
    Map<String, dynamic>? metaDataFromDelegate,
  }) async {
    final caption = _captionFromMediaList(mediaList);
    final isAllowed = await IsmChatProperties
        .chatPageProperties.messageAllowedConfig
        .shouldAllowOutboundSend(
      context:
          IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
      conversation: IsmChatUtility.chatPageController.conversation!,
      customType: IsmChatCustomMessageType.multipleAttachments,
      messageText: caption,
    );
    if (!isAllowed) {
      return;
    }

    final hadMediaCaption = mediaList.any((media) {
      final trimmed = media.caption?.trim() ?? '';
      return trimmed.isNotEmpty &&
          !IsmChatUtility.isOutboundMediaCaptionPlaceholder(trimmed);
    });
    if (!hadMediaCaption && caption.isNotEmpty) {
      _controller.chatInputController.clear();
    }

    final mediaPreviewLabel =
        IsmChatUtility.multipleMediaBatchLabelFromWebMedia(mediaList);
    final sentAt = _controller.nextUniqueMediaSentAt();
    final localAttachments = <AttachmentModel>[];
    for (var i = 0; i < mediaList.length; i++) {
      localAttachments.add(
        await _localAttachmentForPickedMedia(
          media: mediaList[i],
          sentAt: sentAt,
          index: i,
        ),
      );
    }

    // Caption lives in metadata only; body is the batch preview placeholder.
    final body = mediaPreviewLabel;

    final mediaMessage = IsmChatMessageModel(
      body: body,
      conversationId: conversationId,
      senderInfo: _controller.currentUser,
      customType: IsmChatCustomMessageType.multipleAttachments,
      attachments: localAttachments,
      deliveredToAll: false,
      messageId: '',
      deviceId: IsmChatConfig.communicationConfig.projectConfig.deviceId,
      messageType: IsmChatMessageType.normal,
      messagingDisabled: false,
      parentMessageId: '',
      readByAll: false,
      sentAt: sentAt,
      sentByMe: true,
      isUploading: true,
      mentionedUsers: _controller.captionMentionedUsers(caption),
      metaData: IsmChatMetaData(
        messageSentAt: sentAt,
        isDownloaded: true,
        caption: IsmChatUtility.outboundAttachmentCaptionMeta(caption),
        customMetaData: IsmChatUtility.mergeMultipleMediaPreviewMeta(
          existing: metaDataFromDelegate,
          previewLabel: mediaPreviewLabel,
        ),
      ),
    );

    // Composed inside a thread? Stamp the echo so the row, the pending
    // save and the API call agree; no-op for channel sends.
    IsmChatThreadCoordinator.stampThreadTarget(
      mediaMessage,
      _controller.threadSendTarget,
    );
    _controller.addLocalOutgoingRow(mediaMessage);
    unawaited(_controller.scrollDown());

    // Held before the pending save, so a flush cannot send it as well.
    final releaseSend =
        IsmChatInFlightSends.hold(mediaMessage.conversationId, sentAt);
    try {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(mediaMessage, IsmChatDbBox.pending);
        _controller.updateLastMessagOnCurrentTime(mediaMessage);
      }

      final notificationTitle =
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '';
      final outgoingAttachments = <Map<String, dynamic>>[];
      // One progress for the whole album, sized up front so it does not jump
      // back as each file starts.
      final upload = IsmChatUploads.begin(sentAt)
        ..expect(
          localAttachments.fold<int>(0, (sum, a) => sum + (a.size ?? 0)),
        );
      try {
        for (var i = 0; i < mediaList.length; i++) {
          final map = await _uploadPickedMediaAttachment(
            conversationId: conversationId,
            media: mediaList[i],
            local: localAttachments[i],
            upload: upload,
          );
          if (map == null || upload.isCancelled) {
            _markUploadFailed(sentAt);
            return;
          }
          outgoingAttachments.add(map);
          final uploadedAttachment = _attachmentFromOutgoingMap(
            map,
            fallback: localAttachments[i],
          );
          _replaceMultipleAttachment(
            sentAt: sentAt,
            index: i,
            attachment: uploadedAttachment,
          );
          // Persist CDN URLs into the pending row so reconnect retry skips
          // attachments that already uploaded and only re-uploads the rest.
          await _persistPendingMultipleAttachment(
            conversationId: conversationId,
            sentAt: sentAt,
            index: i,
            attachment: uploadedAttachment,
          );
        }
      } finally {
        // The files are up; posting the message can no longer be cancelled.
        IsmChatUploads.end(upload);
      }

      await _controller.sendMessage(
        body: body,
        conversationId: conversationId,
        createdAt: sentAt,
        deviceId: mediaMessage.deviceId ?? '',
        messageType: mediaMessage.messageType?.value ?? 0,
        notificationBody: mediaPreviewLabel,
        notificationTitle: notificationTitle,
        attachments: outgoingAttachments,
        customType: IsmChatCustomMessageType.multipleAttachments.value,
        metaData: mediaMessage.metaData,
        isBroadcast: _controller.isBroadcast,
        localEcho: mediaMessage,
      );
      _clearMessageUploadingState(sentAt);
    } finally {
      releaseSend();
    }
  }

  /// First preview caption, otherwise text still in the composer.
  String _captionFromMediaList(List<WebMediaModel> mediaList) {
    for (final media in mediaList) {
      final resolved = IsmChatUtility.resolveOutboundMediaCaption(
        mediaCaption: media.caption,
      );
      if (resolved.isNotEmpty) {
        return resolved;
      }
    }
    return IsmChatUtility.resolveOutboundMediaCaption(
      composerText: _controller.chatInputController.text,
    );
  }

  void _clearComposerIfUsedAsMediaCaption({
    required String resolvedCaption,
    String? mediaCaption,
  }) {
    final trimmedMediaCaption = mediaCaption?.trim() ?? '';
    final hadMediaCaption = trimmedMediaCaption.isNotEmpty &&
        !IsmChatUtility.isOutboundMediaCaptionPlaceholder(trimmedMediaCaption);
    if (!hadMediaCaption && resolvedCaption.isNotEmpty) {
      _controller.chatInputController.clear();
    }
  }

  /// Local row shown in the grid while this file is still uploading.
  ///
  /// GIFs picked with other files use image (mediaType 0). customType on
  /// the message stays AttachmentMessage:Multiple.
  ///
  /// [mediaUrl] is an [IsmChatPendingMediaStore] path (or web byte string) so
  /// pending retry still has every file after the picker URI is gone.
  Future<AttachmentModel> _localAttachmentForPickedMedia({
    required WebMediaModel media,
    required int sentAt,
    required int index,
  }) async {
    final extension = media.platformFile.extension;
    final mediaType =
        media.isVideo ? IsmChatMediaType.video : IsmChatMediaType.image;
    final bytes = media.platformFile.bytes ?? Uint8List(0);
    final name = media.platformFile.name ?? 'media_$index';
    final mediaId = '${sentAt}_$index';
    final localPath = await _resolveLocalMediaPath(
      webMediaModel: media,
      bytes: bytes,
      nameWithExtension: name,
      sentAt: sentAt,
      index: index,
    );
    final thumbnailBytes = media.platformFile.thumbnailBytes;
    final thumbnailUrl =
        media.isVideo && thumbnailBytes != null && thumbnailBytes.isNotEmpty
            ? thumbnailBytes.toString()
            : localPath;

    final pixelSize = mediaType == IsmChatMediaType.image
        ? IsmChatImageAttachmentDimensions.forOutboundPick(
            bytes: bytes.isNotEmpty ? bytes : null,
            localPath: localPath,
          )
        : null;

    return AttachmentModel(
      attachmentType: mediaType,
      thumbnailUrl: thumbnailUrl,
      size: media.platformFile.size,
      name: name,
      mimeType: mimeTypeForAttachmentExtension(
        extension,
        mediaType: mediaType,
      ),
      mediaUrl: localPath,
      mediaId: mediaId,
      bytes: bytes,
      extension: extension,
      mediaWidth: pixelSize?.width,
      mediaHeight: pixelSize?.height,
    );
  }

  /// Presign + upload for one file in a multi-attachment message.
  ///
  /// Same steps as ismPostMediaUrl (presigned URL, then the file bytes, then
  /// a video thumbnail). Does not call sendMessage.
  Future<Map<String, dynamic>?> _uploadPickedMediaAttachment({
    required String conversationId,
    required WebMediaModel media,
    required AttachmentModel local,
    IsmChatUpload? upload,
  }) async {
    try {
      final body = await _uploadBodyForOutgoingMedia(media) ??
          await _uploadBodyFromStoredAttachment(local);
      if (body == null) {
        return null;
      }
      final mediaType = local.attachmentType ?? IsmChatMediaType.image;
      final nameWithExtension = local.name ?? '';
      final mediaId = local.mediaId ?? '';
      final needsThumbnail = mediaType == IsmChatMediaType.video;

      PresignedUrlModel? presignedUrlModel;
      SameNameUploadOutcome? mediaOutcome;
      var forceUploadOnMessage = false;
      if (_controller.isBroadcast) {
        presignedUrlModel = await _controller.commonController.getPresignedUrl(
          isLoading: false,
          mediaExtension: local.extension ?? '',
          userIdentifier:
              IsmChatConfig.communicationConfig.userConfig.userEmail ?? '',
          body: body,
          upload: upload,
        );
      } else {
        final outcome =
            await _controller.commonController.postMediaUrlWithSameNameHandling(
          conversationId: conversationId,
          nameWithExtension: nameWithExtension,
          mediaType: mediaType.value,
          mediaId: mediaId,
          body: body,
          upload: upload,
          isLoading: false,
          conversationType: _messagePresignConversationType,
        );
        if (outcome == null || outcome.cancelled) {
          return null;
        }
        mediaOutcome = outcome;
        presignedUrlModel = outcome.presigned;
        forceUploadOnMessage = outcome.forceUploadOnMessage;
      }

      final mediaUrlPath = presignedUrlModel?.mediaUrl ?? '';
      final resolvedMediaId = _controller.isBroadcast
          ? mediaId
          : mediaOutcome?.resolveOutgoingMediaId(clientMediaId: mediaId) ??
              presignedUrlModel?.mediaId ??
              '';
      if (mediaUrlPath.isEmpty || resolvedMediaId.isEmpty) {
        return null;
      }

      var thumbnailUrlPath = mediaUrlPath;
      if (needsThumbnail) {
        if (!_controller.isBroadcast &&
            mediaOutcome != null &&
            mediaOutcome.isReshareExistingFile &&
            (presignedUrlModel?.thumbnailUrl?.isNotEmpty ?? false)) {
          thumbnailUrlPath = presignedUrlModel!.thumbnailUrl!;
        } else {
        final thumbnailBytes =
            media.platformFile.thumbnailBytes ?? Uint8List(0);
        PresignedUrlModel? thumbPresigned;
        if (_controller.isBroadcast) {
          thumbPresigned = await _controller.commonController.getPresignedUrl(
            isLoading: false,
            mediaExtension: 'png',
            userIdentifier:
                IsmChatConfig.communicationConfig.userConfig.userEmail ?? '',
            bytes: thumbnailBytes,
            upload: upload,
          );
          thumbnailUrlPath = thumbPresigned?.mediaUrl ?? mediaUrlPath;
        } else {
          final thumbOutcome = await _controller.commonController
              .postMediaUrlWithSameNameHandling(
            conversationId: conversationId,
            nameWithExtension: '$mediaId.png',
            mediaType: IsmChatMediaType.image.value,
            mediaId: mediaId,
            bytes: thumbnailBytes,
            upload: upload,
            isLoading: false,
            isUpdateThumbnail: true,
            conversationType: _messagePresignConversationType,
          );
          if (thumbOutcome == null || thumbOutcome.cancelled) {
            return null;
          }
          thumbPresigned = thumbOutcome.presigned;
          thumbnailUrlPath = thumbPresigned?.thumbnailUrl ?? '';
          if (thumbnailUrlPath.isEmpty) {
            thumbnailUrlPath = mediaUrlPath;
          }
        }
        }
      }

      return AttachmentModel(
        thumbnailUrl: thumbnailUrlPath,
        size: local.size,
        name: local.name,
        mimeType: local.mimeType,
        mediaUrl: mediaUrlPath,
        mediaId: resolvedMediaId,
        extension: local.extension,
        attachmentType: mediaType,
        stillUrl: thumbnailUrlPath,
        forceUpload: forceUploadOnMessage ? true : null,
      ).toOutgoingMap();
    } catch (e, st) {
      IsmChatLog.error(e, st);
      return null;
    }
  }

  /// Keeps local preview fields when the upload map omits them.
  AttachmentModel _attachmentFromOutgoingMap(
    Map<String, dynamic> map, {
    required AttachmentModel fallback,
  }) {
    final parsed = AttachmentModel.fromMap(map);
    return parsed.copyWith(
      bytes: fallback.bytes,
      mimeType: (parsed.mimeType?.isNotEmpty == true)
          ? parsed.mimeType
          : fallback.mimeType,
      extension: (parsed.extension?.isNotEmpty == true)
          ? parsed.extension
          : fallback.extension,
      name: (parsed.name?.isNotEmpty == true) ? parsed.name : fallback.name,
      attachmentType: parsed.attachmentType ?? fallback.attachmentType,
      mediaWidth: parsed.mediaWidth ?? fallback.mediaWidth,
      mediaHeight: parsed.mediaHeight ?? fallback.mediaHeight,
    );
  }

  void _replaceMultipleAttachment({
    required int sentAt,
    required int index,
    required AttachmentModel attachment,
  }) {
    // Routes to the channel list or the open thread panel, whichever holds
    // this echo (see [IsmChatPageController.mutateLocalRow]).
    _controller.mutateLocalRow(sentAt, (current) {
      final list = List<AttachmentModel>.from(current.attachments ?? const []);
      if (index < 0 || index >= list.length) {
        return false;
      }
      list[index] = attachment;
      current.attachments = list;
      return true;
    });
  }

  /// Writes one uploaded attachment back into the pending DB row.
  ///
  /// Live Multiple upload updates the in-memory echo via
  /// [_replaceMultipleAttachment] only; without this, a mid-batch network
  /// drop leaves pending with all local paths and reconnect re-uploads
  /// everything (or fails if picker files are gone). CDN URLs are skipped
  /// by [_resolvePendingAttachments] via `isForceValidUrl`.
  Future<void> _persistPendingMultipleAttachment({
    required String conversationId,
    required int sentAt,
    required int index,
    required AttachmentModel attachment,
  }) async {
    if (_controller.isBroadcast || conversationId.isEmpty) {
      return;
    }
    await IsmChatConfig.dbWrapper?.updateConversation(
      conversationId: conversationId,
      dbBox: IsmChatDbBox.pending,
      update: (latest) {
        final pending = latest?.messages;
        final key = '$sentAt';
        if (latest == null ||
            pending == null ||
            !pending.containsKey(key)) {
          return null;
        }
        final row = pending[key]!;
        final list = List<AttachmentModel>.from(row.attachments ?? const []);
        if (index < 0 || index >= list.length) {
          return null;
        }
        list[index] = attachment;
        row.attachments = list;
        return latest.copyWith(
          messages: Map<String, IsmChatMessageModel>.from(pending)..[key] = row,
        );
      },
    );
  }

  /// Sends a video message.
  ///
  /// [conversationId] - ID of the conversation
  /// [userId] - ID of the user
  /// [webMediaModel] - Web media model containing video data
  ///
  /// Note: This method requires `createConversation` and `ismPostMediaUrl`
  /// to be available through other mixins on the controller.
  Future<void> sendVideo({
    required String conversationId,
    required String userId,
    required WebMediaModel webMediaModel,
    Map<String, dynamic>? metaDataFromDelegate,
    int? preAssignedSentAt,
    bool skipConversationCreate = false,
    bool deferUpload = false,
  }) async {
    if (!skipConversationCreate) {
      conversationId = await _controller.createConversation(
        conversationId: conversationId,
        userId: userId,
      );
      if (_controller._abortSendWithoutConversation(conversationId)) return;
    }
    final sentAt = preAssignedSentAt ?? _controller.nextUniqueMediaSentAt();
    final thumbnailBytes = webMediaModel.platformFile.thumbnailBytes;
    // Thumbnails keep the video's shape; sent so receivers size the bubble
    // before the thumbnail downloads.
    final thumbnailSize =
        IsmChatImageAttachmentDimensions.headerDimensions(thumbnailBytes);
    final nameWithExtension = webMediaModel.platformFile.name;
    final mediaId = '$sentAt';
    final extension = webMediaModel.platformFile.extension;
    final localPath = await _resolveLocalMediaPath(
      webMediaModel: webMediaModel,
      bytes: webMediaModel.platformFile.bytes ?? Uint8List(0),
      nameWithExtension: nameWithExtension ?? 'video.mp4',
      sentAt: sentAt,
    );
    final caption = IsmChatUtility.resolveOutboundMediaCaption(
      mediaCaption: webMediaModel.caption,
      composerText: _controller.chatInputController.text,
    );
    _clearComposerIfUsedAsMediaCaption(
      resolvedCaption: caption,
      mediaCaption: webMediaModel.caption,
    );
    final body = IsmChatUtility.outboundAttachmentBody(
      caption,
      mediaType: IsmChatMediaType.video,
    );

    final videoMessage = IsmChatMessageModel(
      body: body,
      conversationId: conversationId,
      senderInfo: _controller.currentUser,
      customType: _controller.isreplying
          ? IsmChatCustomMessageType.reply
          : IsmChatCustomMessageType.video,
      attachments: [
        AttachmentModel(
          attachmentType: IsmChatMediaType.video,
          thumbnailUrl: thumbnailBytes.toString(),
          size: webMediaModel.platformFile.size ?? 0,
          name: nameWithExtension,
          mimeType: extension,
          mediaUrl: localPath,
          mediaId: mediaId,
          extension: extension,
          mediaWidth: thumbnailSize?.width,
          mediaHeight: thumbnailSize?.height,
        )
      ],
      deliveredToAll: false,
      messageId: '',
      deviceId: IsmChatConfig.communicationConfig.projectConfig.deviceId,
      messageType: _controller.isreplying
          ? IsmChatMessageType.reply
          : IsmChatMessageType.normal,
      messagingDisabled: false,
      parentMessageId:
          _controller.isreplying ? _controller.replayMessage?.messageId : '',
      readByAll: false,
      sentAt: sentAt,
      sentByMe: true,
      isUploading: true,
      mentionedUsers: _controller.captionMentionedUsers(caption),
      metaData: IsmChatMetaData(
        messageSentAt: sentAt,
        isDownloaded: true,
        caption: IsmChatUtility.outboundAttachmentCaptionMeta(caption),
        customMetaData: metaDataFromDelegate,
        replyMessage: _controller.isreplying
            ? IsmChatReplyMessageModel(
                forMessageType: IsmChatCustomMessageType.video,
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
      videoMessage,
      _controller.threadSendTarget,
    );
    _controller.addLocalOutgoingRow(videoMessage);
    if (!deferUpload) {
      unawaited(_controller.scrollDown());
      _controller.isreplying = false;
    }

    // A deferred row is held by the batch that uploads it.
    final releaseSend = deferUpload
        ? null
        : IsmChatInFlightSends.hold(conversationId, sentAt);
    try {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(videoMessage, IsmChatDbBox.pending);

        _controller.updateLastMessagOnCurrentTime(
          videoMessage,
          save: !deferUpload,
        );
      }

      if (deferUpload) {
        return;
      }

      await _completeDeferredVideoUpload(
        sentAt: sentAt,
        webMediaModel: webMediaModel,
        conversationId: conversationId,
      );
    } finally {
      releaseSend?.call();
    }
  }

  Future<void> _completeDeferredVideoUpload({
    required int sentAt,
    required WebMediaModel webMediaModel,
    required String conversationId,
  }) async {
    final videoMessage = _controller.localOutgoingRow(sentAt);
    if (videoMessage == null) {
      return;
    }
    final body = await _uploadBodyForOutgoingMedia(webMediaModel) ??
        await _uploadBodyFromStoredAttachment(
          videoMessage.attachments?.firstOrNull,
        );
    if (body == null) {
      _markUploadFailed(sentAt);
      return;
    }
    final thumbnailBytes = webMediaModel.platformFile.thumbnailBytes;
    final thumbnailNameWithExtension = '$sentAt.png';
    final thumbnailMediaId = '$sentAt';
    final nameWithExtension = webMediaModel.platformFile.name;
    final mediaId = '$sentAt';

    final notificationTitle =
        IsmChatConfig.communicationConfig.userConfig.userName ??
            _controller.conversationController.userDetails?.userName ??
            '';
    await _controller.ismPostMediaUrl(
      imageAndFile: false,
      body: body,
      createdAt: sentAt,
      ismChatChatMessageModel: videoMessage,
      mediaId: mediaId,
      mediaType: IsmChatMediaType.video.value,
      nameWithExtension: nameWithExtension ?? '',
      notificationBody: IsmChatStrings.video,
      thumbnailNameWithExtension: thumbnailNameWithExtension,
      thumbnailMediaId: thumbnailMediaId,
      thumbnailBytes: thumbnailBytes,
      thumbanilMediaType: IsmChatMediaType.image.value,
      notificationTitle: notificationTitle,
    );
  }

  /// Sends an image message.
  ///
  /// [conversationId] - ID of the conversation
  /// [userId] - ID of the user
  /// [webMediaModel] - Web media model containing image data
  ///
  /// Note: This method requires `createConversation` and `ismPostMediaUrl`
  /// to be available through other mixins on the controller.
  Future<void> sendImage({
    required String conversationId,
    required String userId,
    required WebMediaModel webMediaModel,
    Map<String, dynamic>? metaDataFromDelegate,
    int? preAssignedSentAt,
    bool skipConversationCreate = false,
    bool deferUpload = false,
  }) async {
    if (!skipConversationCreate) {
      conversationId = await _controller.createConversation(
          conversationId: conversationId, userId: userId);
      if (_controller._abortSendWithoutConversation(conversationId)) return;
    }
    final sentAt = preAssignedSentAt ?? _controller.nextUniqueMediaSentAt();
    final nameWithExtension = webMediaModel.platformFile.name;
    final mediaId = sentAt.toString();
    final extension = webMediaModel.platformFile.extension;
    final localPath = await _resolveLocalMediaPath(
      webMediaModel: webMediaModel,
      bytes: webMediaModel.platformFile.bytes ?? Uint8List(0),
      nameWithExtension: nameWithExtension ?? 'image.jpg',
      sentAt: sentAt,
    );
    final caption = IsmChatUtility.resolveOutboundMediaCaption(
      mediaCaption: webMediaModel.caption,
      composerText: _controller.chatInputController.text,
    );
    _clearComposerIfUsedAsMediaCaption(
      resolvedCaption: caption,
      mediaCaption: webMediaModel.caption,
    );
    final body = IsmChatUtility.outboundAttachmentBody(
      caption,
      mediaType: IsmChatMediaType.image,
    );
    final pixelSize = IsmChatImageAttachmentDimensions.forOutboundPick(
      bytes: webMediaModel.platformFile.bytes,
      localPath: kIsWeb ? null : localPath,
    );
    final imageMessage = IsmChatMessageModel(
      body: body,
      conversationId: conversationId,
      senderInfo: _controller.currentUser,
      customType: _controller.isreplying
          ? IsmChatCustomMessageType.reply
          : IsmChatCustomMessageType.image,
      attachments: [
        AttachmentModel(
          attachmentType: IsmChatMediaType.image,
          thumbnailUrl: localPath,
          size: webMediaModel.platformFile.size,
          name: nameWithExtension,
          mimeType: extension,
          mediaUrl: localPath,
          mediaId: mediaId,
          bytes: webMediaModel.platformFile.bytes,
          extension: extension,
          mediaWidth: pixelSize?.width,
          mediaHeight: pixelSize?.height,
        )
      ],
      deliveredToAll: false,
      messageId: '',
      deviceId: IsmChatConfig.communicationConfig.projectConfig.deviceId,
      messageType: _controller.isreplying
          ? IsmChatMessageType.reply
          : IsmChatMessageType.normal,
      messagingDisabled: false,
      parentMessageId:
          _controller.isreplying ? _controller.replayMessage?.messageId : '',
      readByAll: false,
      sentAt: sentAt,
      sentByMe: true,
      isUploading: true,
      mentionedUsers: _controller.captionMentionedUsers(caption),
      metaData: IsmChatMetaData(
        messageSentAt: sentAt,
        isDownloaded: true,
        caption: IsmChatUtility.outboundAttachmentCaptionMeta(caption),
        customMetaData: metaDataFromDelegate,
        replyMessage: _controller.isreplying
            ? IsmChatReplyMessageModel(
                forMessageType: IsmChatCustomMessageType.image,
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
      imageMessage,
      _controller.threadSendTarget,
    );
    _controller.addLocalOutgoingRow(imageMessage);
    if (!deferUpload) {
      unawaited(_controller.scrollDown());
      _controller.isreplying = false;
    }

    // A deferred row is held by the batch that uploads it.
    final releaseSend = deferUpload
        ? null
        : IsmChatInFlightSends.hold(conversationId, sentAt);
    try {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(imageMessage, IsmChatDbBox.pending);

        _controller.updateLastMessagOnCurrentTime(
          imageMessage,
          save: !deferUpload,
        );
      }

      if (deferUpload) {
        return;
      }

      await _completeDeferredImageUpload(
        sentAt: sentAt,
        webMediaModel: webMediaModel,
      );
    } finally {
      releaseSend?.call();
    }
  }

  Future<void> _completeDeferredImageUpload({
    required int sentAt,
    required WebMediaModel webMediaModel,
  }) async {
    final imageMessage = _controller.localOutgoingRow(sentAt);
    if (imageMessage == null) {
      return;
    }
    // Same as Multiple/video: picker bytes or disk. Fall back to the durable
    // pending path when goBack() cleared the gallery URI.
    final body = await _uploadBodyForOutgoingMedia(webMediaModel) ??
        await _uploadBodyFromStoredAttachment(
          imageMessage.attachments?.firstOrNull,
        );
    if (body == null) {
      _markUploadFailed(sentAt);
      return;
    }
    final nameWithExtension = webMediaModel.platformFile.name;
    final mediaId = sentAt.toString();
    final notificationTitle =
        IsmChatConfig.communicationConfig.userConfig.userName ??
            _controller.conversationController.userDetails?.userName ??
            '';
    await _controller.ismPostMediaUrl(
      body: body,
      createdAt: sentAt,
      ismChatChatMessageModel: imageMessage,
      mediaId: mediaId,
      mediaType: IsmChatMediaType.image.value,
      nameWithExtension: nameWithExtension ?? '',
      notificationBody: IsmChatStrings.sentImage,
      imageAndFile: true,
      notificationTitle: notificationTitle,
    );
  }

  /// Sends a message with a remote media URL (image, GIF, sticker).
  ///
  /// Pass [mediaWidth]/[mediaHeight] when known (e.g. Giphy) so the chat
  /// bubble can reserve the correct aspect ratio before the GIF finishes
  /// decoding — avoids expand-then-shrink on Android.
  Future<void> sendMessageWithMediaUrl({
    required String conversationId,
    required String userId,
    required String mediaUrl,
    required IsmChatMediaType mediaType,
    required String body,
    required String notificationBody,
    required String nameWithExtension,
    required String mediaId,
    String? caption,
    String? extension,
    String? stillUrl,
    int? size,
    int? mediaWidth,
    int? mediaHeight,
    bool sendPushNotification = true,
    List<String>? searchableTags,
  }) async {
    final chatConversationResponse =
        await IsmChatConfig.dbWrapper?.getConversation(conversationId);
    if (chatConversationResponse == null && !_controller.isBroadcast) {
      _controller.conversation =
          await _controller.commonController.createConversation(
        conversation: _controller.conversation!,
        userId: [userId],
        metaData: _controller.conversation?.metaData,
        searchableTags: [
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '',
          _controller.conversation?.chatName ?? ''
        ],
      );
      conversationId = _controller.conversation?.conversationId ?? '';
      unawaited(
        _controller.getConverstaionDetails(),
      );
    }

    final sentAt = DateTime.now().millisecondsSinceEpoch;
    final resolvedExtension = extension ??
        (nameWithExtension.contains('.')
            ? nameWithExtension.split('.').last
            : 'gif');
    final wireBody = IsmChatUtility.outboundAttachmentBody(
      caption,
      mediaType: mediaType,
    );
    final mediaMessage = IsmChatMessageModel(
      body: wireBody,
      conversationId: conversationId,
      senderInfo: _controller.currentUser,
      customType: _controller.isreplying
          ? IsmChatCustomMessageType.reply
          : IsmChatCustomMessageType.image,
      attachments: [
        AttachmentModel(
          attachmentType: mediaType,
          thumbnailUrl: mediaUrl,
          size: size ?? 0,
          name: nameWithExtension,
          mimeType: resolvedExtension,
          mediaUrl: mediaUrl,
          mediaId: mediaId,
          extension: resolvedExtension,
          stillUrl: stillUrl ?? mediaUrl,
          mediaWidth: mediaWidth,
          mediaHeight: mediaHeight,
        )
      ],
      deliveredToAll: false,
      messageId: '',
      deviceId: IsmChatConfig.communicationConfig.projectConfig.deviceId,
      messageType: _controller.isreplying
          ? IsmChatMessageType.reply
          : IsmChatMessageType.normal,
      messagingDisabled: false,
      parentMessageId:
          _controller.isreplying ? _controller.replayMessage?.messageId : '',
      readByAll: false,
      sentAt: sentAt,
      sentByMe: true,
      isUploading: false,
      metaData: IsmChatMetaData(
        messageSentAt: sentAt,
        isDownloaded: true,
        caption: IsmChatUtility.outboundAttachmentCaptionMeta(caption),
        replyMessage: _controller.isreplying
            ? IsmChatReplyMessageModel(
                forMessageType: IsmChatCustomMessageType.image,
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
      mediaMessage,
      _controller.threadSendTarget,
    );
    _controller.addLocalOutgoingRow(mediaMessage);
    unawaited(_controller.scrollDown());
    _controller.isreplying = false;
    // Held before the pending save, so a flush cannot send it as well.
    final releaseSend =
        IsmChatInFlightSends.hold(mediaMessage.conversationId, sentAt);
    try {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(mediaMessage, IsmChatDbBox.pending);

        _controller.updateLastMessagOnCurrentTime(mediaMessage);
      }

      final notificationTitle =
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '';
      final attachment =
          mediaMessage.attachments?.first.toOutgoingMap() ?? <String, dynamic>{};

      await _controller.sendMessage(
        metaData: mediaMessage.metaData,
        deviceId: mediaMessage.deviceId ?? '',
        body: wireBody,
        customType: _resolveOutgoingCustomType(mediaMessage),
        createdAt: mediaMessage.sentAt,
        conversationId: mediaMessage.conversationId ?? '',
        messageType: mediaMessage.messageType?.value ?? 0,
        notificationBody: notificationBody,
        notificationTitle: notificationTitle,
        attachments: [attachment],
        isBroadcast: _controller.isBroadcast,
        parentMessageId: mediaMessage.parentMessageId,
        localEcho: mediaMessage,
        sendPushNotification: sendPushNotification,
        searchableTags: searchableTags ??
            _gifStickerSearchableTags(mediaType, nameWithExtension),
      );
    } finally {
      releaseSend();
    }
  }

  /// Sends a message with an image URL.
  ///
  /// [conversationId] - ID of the conversation
  /// [userId] - ID of the user
  /// [imageUrl] - URL of the image to send
  /// [caption] - Optional caption for the image
  /// [sendPushNotification] - Whether to send push notification
  ///
  /// Note: This method requires `sendMessage` to be available through
  /// send_message_core mixin on the controller.
  Future<void> sendMessageWithImageUrl({
    required String conversationId,
    required String userId,
    required String imageUrl,
    String? caption,
    bool sendPushNotification = false,
  }) async {
    final nameWithExtension = imageUrl.split('/').last;
    var mediaId = nameWithExtension.replaceAll(RegExp(r'[^0-9]'), '');
    if (mediaId.isEmpty) {
      mediaId = DateTime.now().millisecondsSinceEpoch.toString();
    }
    final extension = nameWithExtension.split('.').last;
    int? size;
    try {
      final bytes = await IsmChatUtility.getUint8ListFromUrl(imageUrl);
      size = bytes.length;
    } catch (_) {
      size = 0;
    }

    await sendMessageWithMediaUrl(
      conversationId: conversationId,
      userId: userId,
      mediaUrl: imageUrl,
      mediaType: IsmChatMediaType.image,
      body: IsmChatUtility.outboundAttachmentBody(
        caption,
        mediaType: IsmChatMediaType.image,
      ),
      notificationBody: IsmChatStrings.sentImage,
      nameWithExtension: nameWithExtension,
      mediaId: mediaId,
      caption: caption,
      extension: extension,
      size: size,
      sendPushNotification: sendPushNotification,
    );
  }

  /// Posts media URL to the server and sends the message.
  ///
  /// This method handles uploading media files and sending the message with
  /// the uploaded media URL. It supports both regular conversations and broadcasts.
  ///
  /// Note: This method requires `sendMessage` to be available through
  /// send_message_core mixin on the controller.
  Future<void> ismPostMediaUrl({
    required IsmChatMessageModel ismChatChatMessageModel,
    required String notificationBody,
    required String notificationTitle,
    required String nameWithExtension,
    required int createdAt,
    required int mediaType,
    required bool? imageAndFile,
    required String mediaId,
    Uint8List? bytes,
    // The file to upload, read while it uploads; takes the place of [bytes].
    IsmChatUploadBody? body,
    String? thumbnailNameWithExtension,
    String? thumbnailMediaId,
    int? thumbanilMediaType,
    Uint8List? thumbnailBytes,
    bool isLoading = false,
    // Set only when there are no thumbnail bytes. Word and Excel pass a JPEG
    // (`{mediaId}-thumb.jpg`), the same shape web uses for thumbnailUrl.
    bool skipThumbnail = false,
  }) async {
    // Progress and cancel for the bubble. Owned here unless a caller that
    // uploads more for this message started it.
    final ownsUpload = IsmChatUploads.of(createdAt) == null;
    final upload = IsmChatUploads.begin(createdAt);
    try {
      PresignedUrlModel? presignedUrlModel;
      SameNameUploadOutcome? mainMediaOutcome;
      var forceUploadOnMessage = false;
      if (_controller.isBroadcast) {
        presignedUrlModel = await _controller.commonController.getPresignedUrl(
          isLoading: isLoading,
          mediaExtension:
              ismChatChatMessageModel.attachments?.first.extension ?? '',
          userIdentifier:
              IsmChatConfig.communicationConfig.userConfig.userEmail ?? '',
          bytes: bytes,
          body: body,
          upload: upload,
        );
      } else {
        final outcome =
            await _controller.commonController.postMediaUrlWithSameNameHandling(
          conversationId: ismChatChatMessageModel.conversationId ?? '',
          nameWithExtension: nameWithExtension,
          mediaType: mediaType,
          mediaId: mediaId,
          bytes: bytes,
          body: body,
          upload: upload,
          isLoading: isLoading,
          conversationType: _messagePresignConversationType,
        );
        if (outcome == null || outcome.cancelled) {
          _markUploadFailed(createdAt);
          return;
        }
        mainMediaOutcome = outcome;
        presignedUrlModel = outcome.presigned;
        forceUploadOnMessage = outcome.forceUploadOnMessage;
      }
      var mediaUrlPath = '';
      var thumbnailUrlPath = '';
      mediaUrlPath = presignedUrlModel?.mediaUrl ?? '';
      if (_controller.isBroadcast) {
        // mediaId unchanged for broadcast presign path.
      } else {
        final resolved = mainMediaOutcome?.resolveOutgoingMediaId(
              clientMediaId: mediaId,
            ) ??
            presignedUrlModel?.mediaId ??
            '';
        if (resolved.isEmpty) {
          _markUploadFailed(createdAt);
          return;
        }
        mediaId = resolved;
      }
      if (mediaUrlPath.isEmpty) {
        _markUploadFailed(createdAt);
        return;
      }
      if (!(imageAndFile ?? false) && !skipThumbnail) {
        if (!_controller.isBroadcast &&
            mainMediaOutcome != null &&
            mainMediaOutcome.isReshareExistingFile &&
            (presignedUrlModel?.thumbnailUrl?.isNotEmpty ?? false)) {
          thumbnailUrlPath = presignedUrlModel!.thumbnailUrl!;
        } else {
        PresignedUrlModel? thumbPresignModel;
        if (_controller.isBroadcast) {
          thumbPresignModel =
              await _controller.commonController.getPresignedUrl(
            isLoading: isLoading,
            mediaExtension: thumbnailNameWithExtension?.split('.').last ?? '',
            userIdentifier:
                IsmChatConfig.communicationConfig.userConfig.userEmail ?? '',
            // Thumbnail upload must use the thumbnail bytes, not the original file bytes.
            bytes: thumbnailBytes ?? Uint8List(0),
            upload: upload,
          );
        } else {
          final thumbOutcome = await _controller.commonController
              .postMediaUrlWithSameNameHandling(
            conversationId: ismChatChatMessageModel.conversationId ?? '',
            nameWithExtension: thumbnailNameWithExtension ?? '',
            mediaType: thumbanilMediaType ?? 0,
            mediaId: thumbnailMediaId ?? '',
            isLoading: isLoading,
            bytes: thumbnailBytes ?? Uint8List(0),
            upload: upload,
            isUpdateThumbnail: true,
            conversationType: _messagePresignConversationType,
          );
          if (thumbOutcome == null || thumbOutcome.cancelled) {
            _markUploadFailed(createdAt);
            return;
          }
          thumbPresignModel = thumbOutcome.presigned;
        }
        thumbnailUrlPath = _controller.isBroadcast
            ? thumbPresignModel?.mediaUrl ?? ''
            : thumbPresignModel?.thumbnailUrl ?? '';
        }
      }
      // Cancelled as the last byte went out: the message is not sent.
      if (upload.isCancelled) {
        _markUploadFailed(createdAt);
        return;
      }
      // The files are up; posting the message can no longer be cancelled.
      if (ownsUpload) IsmChatUploads.end(upload);
      if (mediaUrlPath.isNotEmpty) {
        // PDF uses the page image. Word/Excel and other files without one use
        // the file URL, which is what a PDF sends when the page render is empty.
        final resolvedThumbnail = !skipThumbnail && !(imageAndFile ?? false)
            ? thumbnailUrlPath
            : mediaUrlPath;
        _updateUploadingMessageMediaUrl(
          createdAt: createdAt,
          mediaUrl: mediaUrlPath,
          thumbnailUrl: resolvedThumbnail,
        );
        final prior = ismChatChatMessageModel.attachments?.firstOrNull;
        final uploadedAttachment = AttachmentModel(
          thumbnailUrl: resolvedThumbnail,
          size: prior?.size ?? 0,
          name: prior?.name,
          mimeType: prior?.mimeType,
          mediaUrl: mediaUrlPath,
          mediaId: mediaId,
          extension: prior?.extension,
          attachmentType: prior?.attachmentType,
          stillUrl: mediaUrlPath,
          mediaWidth: prior?.mediaWidth,
          mediaHeight: prior?.mediaHeight,
          forceUpload: forceUploadOnMessage ? true : null,
        );
        final attachment = <Map<String, dynamic>>[
          uploadedAttachment.toOutgoingMap(),
        ];

        final attachmentType = uploadedAttachment.attachmentType;
        final attachmentName = uploadedAttachment.name ?? '';

        // Note: sendMessage is provided by send_message_core mixin
        await _controller.sendMessage(
          body: ismChatChatMessageModel.body,
          conversationId: ismChatChatMessageModel.conversationId ?? '',
          createdAt: createdAt,
          deviceId: ismChatChatMessageModel.deviceId ?? '',
          messageType: ismChatChatMessageModel.messageType?.value ?? 0,
          notificationBody: notificationBody,
          notificationTitle: notificationTitle,
          attachments: attachment,
          customType: _resolveOutgoingCustomType(ismChatChatMessageModel),
          metaData: ismChatChatMessageModel.metaData,
          isBroadcast: _controller.isBroadcast,
          parentMessageId: ismChatChatMessageModel.parentMessageId,
          localEcho: ismChatChatMessageModel,
          searchableTags: _gifStickerSearchableTags(
            attachmentType,
            attachmentName,
          ),
        );
        _clearMessageUploadingState(createdAt);
      } else {
        IsmChatLog.error(
          'ismPostMediaUrl: presigned upload failed — sendMessage skipped. '
          'presignedMediaType=$mediaType '
          'attachmentType=${ismChatChatMessageModel.attachments?.first.attachmentType?.value}',
        );
        _markUploadFailed(createdAt);
      }
    } catch (e, st) {
      IsmChatLog.error(e, st);
      _markUploadFailed(createdAt);
    } finally {
      if (ownsUpload) IsmChatUploads.end(upload);
    }
  }

  void _updateUploadingMessageMediaUrl({
    required int createdAt,
    required String mediaUrl,
    required String thumbnailUrl,
    bool fallbackThumbnailToMedia = true,
  }) {
    _controller.mutateLocalRow(createdAt, onlyUnsent: true, (current) {
      final attachment = current.attachments?.firstOrNull;
      if (attachment == null) {
        return false;
      }
      current
        ..attachments = [
          attachment.copyWith(
            mediaUrl: mediaUrl,
            thumbnailUrl: thumbnailUrl.isNotEmpty
                ? thumbnailUrl
                : (fallbackThumbnailToMedia ? mediaUrl : ''),
            stillUrl: thumbnailUrl.isNotEmpty ? thumbnailUrl : mediaUrl,
            mediaWidth: attachment.mediaWidth,
            mediaHeight: attachment.mediaHeight,
            bytes: attachment.bytes,
          ),
        ]
        ..isUploading = false;
      return true;
    });
  }

  void _clearMessageUploadingState(int createdAt) {
    _controller.mutateLocalRow(createdAt, (current) {
      if (current.isUploading != true) {
        return false;
      }
      current.isUploading = false;
      return true;
    });
  }

  bool _isGifExtension(String? extension) => extension?.toLowerCase() == 'gif';

  /// App-owned path for a pending outbound media file.
  ///
  /// Never returns a gallery/content URI alone: those vanish after the
  /// picker closes, and [AttachmentModel.toStorageMap] then drops bytes.
  /// [IsmChatPendingMediaStore] keeps a durable copy for offline retry.
  Future<String> _resolveLocalMediaPath({
    required WebMediaModel webMediaModel,
    required Uint8List bytes,
    required String nameWithExtension,
    int sentAt = 0,
    int index = 0,
  }) async {
    if (kIsWeb) {
      if (bytes.isNotEmpty) {
        return bytes.toString();
      }
      return webMediaModel.platformFile.bytes?.toString() ?? '';
    }

    var data = bytes;
    if (data.isEmpty) {
      final existingPath = webMediaModel.platformFile.path ?? '';
      if (existingPath.isNotEmpty) {
        try {
          data = await File(existingPath).readAsBytes();
        } catch (e, st) {
          IsmChatLog.error(e, st);
        }
      }
    }
    if (data.isEmpty) {
      // Live send this session may still read the picker path; pending
      // retry will fail closed if the URI is already gone.
      return webMediaModel.platformFile.path ?? '';
    }

    final durable = await IsmChatPendingMediaStore.copyToDurablePath(
      bytes: data,
      nameWithExtension: nameWithExtension,
      sentAt: sentAt,
      index: index,
    );
    if (durable.isNotEmpty) {
      return durable;
    }
    return webMediaModel.platformFile.path ?? '';
  }

  List<String>? _gifStickerSearchableTags(
    IsmChatMediaType? mediaType,
    String name,
  ) {
    if (mediaType == IsmChatMediaType.gif) {
      return ['/@gif', name];
    }
    if (mediaType == IsmChatMediaType.sticker) {
      return ['/@sticker', name];
    }
    return null;
  }

  String _resolveOutgoingCustomType(IsmChatMessageModel message) {
    if (message.messageType == IsmChatMessageType.reply) {
      return IsmChatCustomMessageType.reply.value;
    }
    final attachmentType = message.attachments?.firstOrNull?.attachmentType;
    if (attachmentType == IsmChatMediaType.gif ||
        attachmentType == IsmChatMediaType.sticker) {
      return attachmentType!.attachmentMessageCustomType;
    }
    return message.customType?.value ?? '';
  }

  /// Sends a GIF picked from gallery or another local source.
  Future<void> sendGif({
    required String conversationId,
    required String userId,
    required WebMediaModel webMediaModel,
    Map<String, dynamic>? metaDataFromDelegate,
    int? preAssignedSentAt,
    bool skipConversationCreate = false,
    bool deferUpload = false,
  }) =>
      _sendVisualAttachment(
        conversationId: conversationId,
        userId: userId,
        webMediaModel: webMediaModel,
        mediaType: IsmChatMediaType.gif,
        notificationBody: IsmChatStrings.sentGif,
        metaDataFromDelegate: metaDataFromDelegate,
        preAssignedSentAt: preAssignedSentAt,
        skipConversationCreate: skipConversationCreate,
        deferUpload: deferUpload,
      );

  /// Handles GIFs / images inserted from the soft keyboard (Gboard, OEM GIF
  /// tray, etc.) via Android's commitContent / IME rich-content API.
  ///
  /// Reuse this from any composer [TextField]/[TextFormField] by wiring
  /// [ContentInsertionConfiguration.onContentInserted] to this method. Without
  /// that configuration Android shows "This app does not support GIFs here".
  Future<void> sendKeyboardInsertedContent(
    KeyboardInsertedContent content,
  ) async {
    if (!(_controller.conversation?.isChattingAllowed == true)) {
      _controller.showDialogCheckBlockUnBlock();
      return;
    }

    final chatContext =
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context;
    if (!(await IsmChatProperties.chatPageProperties.isSendMediaAllowed
            ?.call(chatContext, _controller.conversation) ??
        true)) {
      return;
    }

    final bytes = content.data;
    if (bytes == null || bytes.isEmpty) {
      IsmChatLog.error(
        'Keyboard inserted content had no bytes '
        '(mimeType=${content.mimeType}, uri=${content.uri})',
      );
      IsmChatUtility.showToast('Unable to send media');
      return;
    }

    final extension = _extensionFromMimeType(content.mimeType);
    final isGif = _isGifExtension(extension);
    // Resolve context again after awaits — navigator key may have changed.
    // Reuse shouldAllowOutboundSend so onBeforeSendMessage (not only legacy
    // isMessgeAllowed) gates keyboard-inserted images/GIFs too.
    final allowedContext =
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context;
    final allowed = await IsmChatProperties
        .chatPageProperties.messageAllowedConfig
        .shouldAllowOutboundSend(
      context: allowedContext,
      conversation: _controller.conversation,
      customType: IsmChatCustomMessageType.image,
      messageText: '',
    );
    if (!allowed) {
      return;
    }

    final dataSize = IsmChatUtility.formatBytes(bytes.length);
    final sizeAllowed =
        await IsmChatStorageQuotaGuard.ensureAttachmentSizeAllowed(
      fileBytes: bytes.length,
    );
    if (!sizeAllowed) {
      return;
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final nameWithExtension = 'keyboard_$timestamp.$extension';
    final webMediaModel = WebMediaModel(
      isVideo: false,
      dataSize: dataSize,
      platformFile: IsmchPlatformFile(
        name: nameWithExtension,
        size: bytes.length,
        bytes: bytes,
        extension: extension,
      ),
    );

    try {
      final conversationId = _controller.conversation?.conversationId ?? '';
      final userId = _controller.conversation?.opponentDetails?.userId ?? '';
      if (isGif) {
        await sendGif(
          conversationId: conversationId,
          userId: userId,
          webMediaModel: webMediaModel,
        );
      } else {
        await sendImage(
          conversationId: conversationId,
          userId: userId,
          webMediaModel: webMediaModel,
        );
      }
    } catch (e, st) {
      IsmChatLog.error(e, st);
      IsmChatUtility.showToast('Unable to send media');
    }
  }

  /// Maps common keyboard MIME types to a file extension.
  /// Keep in sync with [kDefaultContentInsertionMimeTypes] plus image/webp.
  String _extensionFromMimeType(String mimeType) {
    final normalized = mimeType.toLowerCase().trim();
    switch (normalized) {
      case 'image/gif':
        return 'gif';
      case 'image/png':
        return 'png';
      case 'image/webp':
        return 'webp';
      case 'image/jpeg':
      case 'image/jpg':
        return 'jpg';
      default:
        // Fall back to subtype when present (e.g. image/heic -> heic).
        final slash = normalized.indexOf('/');
        if (slash != -1 && slash < normalized.length - 1) {
          return normalized.substring(slash + 1);
        }
        return 'png';
    }
  }

  /// Sends a sticker picked from Giphy or another source.
  Future<void> sendSticker({
    required String conversationId,
    required String userId,
    required WebMediaModel webMediaModel,
    Map<String, dynamic>? metaDataFromDelegate,
  }) =>
      _sendVisualAttachment(
        conversationId: conversationId,
        userId: userId,
        webMediaModel: webMediaModel,
        mediaType: IsmChatMediaType.sticker,
        notificationBody: IsmChatStrings.sentSticker,
        metaDataFromDelegate: metaDataFromDelegate,
      );

  /// Sends a Giphy GIF or sticker using its CDN URL (GifSticker API schema).
  Future<void> sendGiphyItem(
    IsmGiphyItem item, {
    required bool isSticker,
  }) async {
    if (!(_controller.conversation?.isChattingAllowed == true)) {
      _controller.showDialogCheckBlockUnBlock();
      return;
    }
    final allowed = await IsmChatProperties
        .chatPageProperties.messageAllowedConfig
        .shouldAllowOutboundSend(
      context:
          IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
      conversation: _controller.conversation,
      customType: IsmChatCustomMessageType.image,
      messageText: '',
    );
    if (!allowed) {
      return;
    }

    final extension = item.extension.isNotEmpty ? item.extension : 'gif';
    final mediaType =
        isSticker ? IsmChatMediaType.sticker : IsmChatMediaType.gif;
    final giphyPath = isSticker ? 'stickers' : 'gifs';
    final displayName =
        'GPHMedia(${isSticker ? 'sticker' : 'gif'}) for ${item.id} --> https://giphy.com/$giphyPath/${item.id}';
    final stillUrl =
        item.previewUrl.isNotEmpty ? item.previewUrl : item.sendUrl;

    try {
      await sendMessageWithMediaUrl(
        conversationId: _controller.conversation?.conversationId ?? '',
        userId: _controller.conversation?.opponentDetails?.userId ?? '',
        mediaUrl: item.sendUrl,
        stillUrl: stillUrl,
        mediaType: mediaType,
        body: IsmChatUtility.outboundAttachmentBody(
          null,
          mediaType: mediaType,
        ),
        notificationBody:
            isSticker ? IsmChatStrings.sentSticker : IsmChatStrings.sentGif,
        nameWithExtension: displayName,
        mediaId: item.id,
        extension: extension,
        // Reserve correct bubble size before the animated GIF finishes loading.
        mediaWidth: item.width,
        mediaHeight: item.height,
        searchableTags: [
          isSticker ? '/@sticker' : '/@gif',
          displayName,
        ],
      );
    } catch (e, st) {
      IsmChatLog.error(e, st);
      IsmChatUtility.showToast('Unable to send media');
    }
  }

  Future<void> _sendVisualAttachment({
    required String conversationId,
    required String userId,
    required WebMediaModel webMediaModel,
    required IsmChatMediaType mediaType,
    required String notificationBody,
    Map<String, dynamic>? metaDataFromDelegate,
    int? preAssignedSentAt,
    bool skipConversationCreate = false,
    bool deferUpload = false,
  }) async {
    if (!skipConversationCreate) {
      conversationId = await _controller.createConversation(
        conversationId: conversationId,
        userId: userId,
      );
      if (_controller._abortSendWithoutConversation(conversationId)) return;
    }
    final sentAt = preAssignedSentAt ?? _controller.nextUniqueMediaSentAt();
    final bytes = webMediaModel.platformFile.bytes ?? Uint8List(0);
    final nameWithExtension = webMediaModel.platformFile.name;
    final mediaId = sentAt.toString();
    final extension = webMediaModel.platformFile.extension;
    final localMediaPath = await _resolveLocalMediaPath(
      webMediaModel: webMediaModel,
      bytes: bytes,
      nameWithExtension: nameWithExtension ?? 'media.gif',
      sentAt: sentAt,
    );
    final forMessageType = mediaType == IsmChatMediaType.sticker
        ? IsmChatCustomMessageType.image
        : IsmChatCustomMessageType.image;
    final caption = IsmChatUtility.resolveOutboundMediaCaption(
      mediaCaption: webMediaModel.caption,
      composerText: _controller.chatInputController.text,
    );
    _clearComposerIfUsedAsMediaCaption(
      resolvedCaption: caption,
      mediaCaption: webMediaModel.caption,
    );
    final body = IsmChatUtility.outboundAttachmentBody(
      caption,
      mediaType: mediaType,
    );

    final visualMessage = IsmChatMessageModel(
      body: body,
      conversationId: conversationId,
      senderInfo: _controller.currentUser,
      customType: _controller.isreplying
          ? IsmChatCustomMessageType.reply
          : IsmChatCustomMessageType.image,
      attachments: [
        AttachmentModel(
          attachmentType: mediaType,
          thumbnailUrl: localMediaPath,
          size: webMediaModel.platformFile.size,
          name: nameWithExtension,
          mimeType: extension,
          mediaUrl: localMediaPath,
          mediaId: mediaId,
          bytes: bytes,
          extension: extension,
        )
      ],
      deliveredToAll: false,
      messageId: '',
      deviceId: IsmChatConfig.communicationConfig.projectConfig.deviceId,
      messageType: _controller.isreplying
          ? IsmChatMessageType.reply
          : IsmChatMessageType.normal,
      messagingDisabled: false,
      parentMessageId:
          _controller.isreplying ? _controller.replayMessage?.messageId : '',
      readByAll: false,
      sentAt: sentAt,
      sentByMe: true,
      isUploading: true,
      mentionedUsers: _controller.captionMentionedUsers(caption),
      metaData: IsmChatMetaData(
        messageSentAt: sentAt,
        isDownloaded: true,
        caption: IsmChatUtility.outboundAttachmentCaptionMeta(caption),
        customMetaData: metaDataFromDelegate,
        replyMessage: _controller.isreplying
            ? IsmChatReplyMessageModel(
                forMessageType: forMessageType,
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
      visualMessage,
      _controller.threadSendTarget,
    );
    _controller.addLocalOutgoingRow(visualMessage);
    if (!deferUpload) {
      unawaited(_controller.scrollDown());
      _controller.isreplying = false;
    }

    // A deferred row is held by the batch that uploads it.
    final releaseSend = deferUpload
        ? null
        : IsmChatInFlightSends.hold(conversationId, sentAt);
    try {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(visualMessage, IsmChatDbBox.pending);

        _controller.updateLastMessagOnCurrentTime(
          visualMessage,
          save: !deferUpload,
        );
      }

      if (deferUpload) {
        return;
      }

      await _completeDeferredVisualUpload(
        sentAt: sentAt,
        webMediaModel: webMediaModel,
        notificationBody: notificationBody,
      );
    } finally {
      releaseSend?.call();
    }
  }

  Future<void> _completeDeferredVisualUpload({
    required int sentAt,
    required WebMediaModel webMediaModel,
    required String notificationBody,
  }) async {
    final visualMessage = _controller.localOutgoingRow(sentAt);
    if (visualMessage == null) {
      return;
    }
    final body = await _uploadBodyForOutgoingMedia(webMediaModel) ??
        await _uploadBodyFromStoredAttachment(
          visualMessage.attachments?.firstOrNull,
        );
    if (body == null) {
      _markUploadFailed(sentAt);
      return;
    }
    final nameWithExtension = webMediaModel.platformFile.name;
    final mediaId = sentAt.toString();
    final notificationTitle =
        IsmChatConfig.communicationConfig.userConfig.userName ??
            _controller.conversationController.userDetails?.userName ??
            '';
    await _controller.ismPostMediaUrl(
      body: body,
      createdAt: sentAt,
      ismChatChatMessageModel: visualMessage,
      mediaId: mediaId,
      mediaType: IsmChatMediaType.image.value,
      nameWithExtension: nameWithExtension ?? '',
      notificationBody: notificationBody,
      imageAndFile: true,
      notificationTitle: notificationTitle,
    );
  }

  void _markUploadFailed(int createdAt) {
    if (IsmChatUploads.of(createdAt)?.isCancelled == true) {
      unawaited(_discardCancelledUpload(createdAt));
      return;
    }
    _clearMessageUploadingState(createdAt);
    _controller.mutateLocalRow(createdAt, (current) {
      current
        ..isInvalidMessage = true
        ..messageId = '';
      return true;
    });
  }

  /// The user cancelled this message's upload: it goes away like a message
  /// never sent, from the list and from the unsent queue (a reconnect would
  /// otherwise upload it again).
  Future<void> _discardCancelledUpload(int createdAt) async {
    final row = _controller.localOutgoingRow(createdAt, onlyUnsent: true);
    if (row == null) return;
    final wasNewest = _controller.messages.every(
      (message) => message.sentAt <= createdAt,
    );
    _controller.removeLocalOutgoingRow(createdAt);
    final conversationId =
        row.conversationId ?? _controller.conversation?.conversationId ?? '';
    if (conversationId.isEmpty || _controller.isBroadcast) return;
    // The send releases its hold while this runs; keep the row held until it
    // is gone, or a waiting flush would send the cancelled message.
    final release = IsmChatInFlightSends.hold(conversationId, createdAt);
    try {
      await IsmChatConfig.dbWrapper?.removePendingMessage(
        conversationId,
        {'$createdAt': row},
      );
    } finally {
      release();
    }
    // It was the chat-list preview: show the newest message left instead.
    final previous = _controller.messages.lastOrNull;
    if (wasNewest &&
        previous != null &&
        previous.customType != IsmChatCustomMessageType.conversationCreated) {
      _controller.updateLastMessagOnCurrentTime(previous);
    }
  }
}

VideoQuality? _resolveVideoCompressionQuality() {
  final config =
      IsmChatProperties.chatPageProperties.attachmentConfig?.videoCompression;
  final IsmChatVideoCompressionSettings settings;
  if (Platform.isIOS) {
    settings = config?.ios ?? const IsmChatVideoCompressionSettings();
  } else if (Platform.isAndroid) {
    settings = config?.android ?? const IsmChatVideoCompressionSettings();
  } else {
    return null;
  }
  if (!settings.enabled) {
    return null;
  }
  return _mapVideoCompressionQuality(settings.quality);
}

VideoQuality _mapVideoCompressionQuality(
  IsmChatVideoCompressionQuality quality,
) {
  switch (quality) {
    case IsmChatVideoCompressionQuality.defaultQuality:
      return VideoQuality.DefaultQuality;
    case IsmChatVideoCompressionQuality.lowQuality:
      return VideoQuality.LowQuality;
    case IsmChatVideoCompressionQuality.mediumQuality:
      return VideoQuality.MediumQuality;
    case IsmChatVideoCompressionQuality.highestQuality:
      return VideoQuality.HighestQuality;
    case IsmChatVideoCompressionQuality.res640x480:
      return VideoQuality.Res640x480Quality;
    case IsmChatVideoCompressionQuality.res960x540:
      return VideoQuality.Res960x540Quality;
    case IsmChatVideoCompressionQuality.res1280x720:
      return VideoQuality.Res1280x720Quality;
    case IsmChatVideoCompressionQuality.res1920x1080:
      return VideoQuality.Res1920x1080Quality;
  }
}

/// What to upload for [webMediaModel] without reading a file into memory:
/// the compressed copy of a video (when compression is on), the bytes the
/// picker already holds, else the picked file itself. Null when none is
/// readable.
Future<IsmChatUploadBody?> _uploadBodyForOutgoingMedia(
  WebMediaModel webMediaModel,
) async {
  if (webMediaModel.isVideo && !kIsWeb && _isMobileLayout) {
    final compressed = await IsmChatUploadBody.file(
      await _compressedVideoPath(webMediaModel),
    );
    if (compressed != null) return compressed;
  }
  final cached = webMediaModel.platformFile.bytes;
  if (cached != null && cached.isNotEmpty) {
    return IsmChatUploadBody.bytes(cached);
  }
  return IsmChatUploadBody.file(webMediaModel.platformFile.path);
}

/// The durable copy kept for an unsent attachment (streamed), else its
/// stored bytes.
Future<IsmChatUploadBody?> _uploadBodyFromStoredAttachment(
  AttachmentModel? attachment,
) async {
  final fromFile = await IsmChatUploadBody.file(
    await IsmChatPendingMediaStore.resolveLocalPath(attachment?.mediaUrl),
  );
  if (fromFile != null) return fromFile;
  final bytes = await IsmChatPendingMediaStore.bytesFromSource(
    source: attachment?.mediaUrl,
    stored: attachment?.bytes,
  );
  return IsmChatPendingMediaStore.hasUploadableBytes(bytes)
      ? IsmChatUploadBody.bytes(bytes)
      : null;
}

bool get _isMobileLayout => IsmChatResponsive.isMobile(
      IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
    );

/// The compressed copy of the picked video, or null when compression is
/// off or fails (the original is sent then).
Future<String?> _compressedVideoPath(WebMediaModel webMediaModel) async {
  final compressionQuality = _resolveVideoCompressionQuality();
  if (compressionQuality == null) return null;
  // MediaCodec / AVFoundation failures and low storage throw here.
  try {
    final mediaInfo = await VideoCompress.compressVideo(
      webMediaModel.platformFile.path ?? '',
      quality: compressionQuality,
      deleteOrigin: false,
    );
    return mediaInfo?.file?.path ?? mediaInfo?.path;
  } catch (e, st) {
    IsmChatLog.error('Video compression failed, sending original: $e', st);
    return null;
  }
}


/// `mimeType` stored on each attachment. Web reads this next to `mediaType`
/// (0 image, 1 video, 2 audio, 3 doc). Reuse this instead of sending the
/// bare extension.
String mimeTypeForAttachmentExtension(
  String? extension, {
  required IsmChatMediaType mediaType,
}) {
  final ext = (extension ?? '').toLowerCase().replaceAll('.', '');
  switch (ext) {
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'gif':
      return 'image/gif';
    case 'webp':
      return 'image/webp';
    case 'heic':
    case 'heif':
      return 'image/heic';
    case 'mp4':
      return mediaType == IsmChatMediaType.audio ? 'audio/mp4' : 'video/mp4';
    case 'mov':
      return 'video/quicktime';
    case 'webm':
      return 'video/webm';
    case 'mkv':
      return 'video/x-matroska';
    case 'mp3':
      return 'audio/mpeg';
    case 'm4a':
    case 'aac':
      return 'audio/mp4';
    case 'wav':
      return 'audio/wav';
    case 'pdf':
      return 'application/pdf';
    case 'doc':
      return 'application/msword';
    case 'docx':
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    case 'xls':
      return 'application/vnd.ms-excel';
    case 'xlsx':
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    case 'txt':
      return 'text/plain';
    default:
      switch (mediaType) {
        case IsmChatMediaType.video:
          return 'video/mp4';
        case IsmChatMediaType.audio:
          return 'audio/mpeg';
        case IsmChatMediaType.file:
          return 'application/pdf';
        default:
          return 'image/jpeg';
      }
  }
}

