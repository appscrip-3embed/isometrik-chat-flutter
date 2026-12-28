part of '../chat_page_controller.dart';
// coverage:ignore-file
// file_picker + pdfx have no VM implementation.

/// Mixin for handling document message sending in the chat page controller.
///
/// Sends PDF, Word (doc/docx), Excel (xls/xlsx), and plain text (.txt). PDFs
/// use a pdfx page image. Office and text files upload a JPEG named
/// `{mediaId}-thumb.jpg`, which is what web puts in `thumbnailUrl` (under
/// Attachments/Images). A `.doc`/`.txt` URL in that field is rejected.
/// It depends on:
/// - `createConversation()` from send_message_core mixin
/// - `ismPostMediaUrl()` from send_message_media mixin
mixin IsmChatPageSendMessageDocumentMixin {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  /// file_picker 13+ loads bytes via [PlatformFile.readAsBytes] (no `withData`).
  Future<Uint8List> _pickedFileBytes(PlatformFile file) => file.readAsBytes();

  /// What to upload for [file]: on devices the file itself, read while it
  /// uploads; on web (or without a readable path) its bytes, also returned.
  Future<({IsmChatUploadBody body, Uint8List? bytes})> _documentUploadSource(
    PlatformFile file,
  ) async {
    final fromFile = await IsmChatUploadBody.file(file.path);
    if (fromFile != null) return (body: fromFile, bytes: null);
    final bytes = await _pickedFileBytes(file);
    return (body: IsmChatUploadBody.bytes(bytes), bytes: bytes);
  }

  /// Bytes for the PDF page renderer: only web renders from memory, and
  /// gets its own copy (the renderer may take over the buffer).
  Uint8List _pdfRenderBytes(Uint8List? bytes) =>
      kIsWeb && bytes != null ? Uint8List.fromList(bytes) : Uint8List(0);

  Future<int> _pickedFileByteLength(PlatformFile file) async {
    final known = file.lengthSync();
    if (known != null) {
      return known;
    }
    if (!kIsWeb && file.path != null && file.path!.isNotEmpty) {
      return File(file.path!).length();
    }
    final length = await file.length();
    if (length != null) {
      return length;
    }
    final bytes = await _pickedFileBytes(file);
    return bytes.length;
  }

  /// Sends a document message.
  ///
  /// [conversationId] - ID of the conversation
  /// [userId] - ID of the user
  ///
  /// Opens a file picker for PDF, Word, Excel, and .txt files and sends them.
  /// Note: This method requires `createConversation` and `ismPostMediaUrl`
  /// to be available through other mixins on the controller.
  void sendDocument({
    required String conversationId,
    required String userId,
  }) async {
    final allowed = await IsmChatProperties
        .chatPageProperties.messageAllowedConfig
        .shouldAllowOutboundSend(
      context:
          IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
      conversation: _controller.conversation,
      customType: IsmChatCustomMessageType.file,
      messageText: _controller.chatInputController.text.trim(),
    );
    if (!allowed) {
      return;
    }

    // Resolve the conversation immediately after the allow-check and before
    // the file picker. Reuse this pattern in other attachment send paths:
    // never send against the inbound/stale id if creation fails or returns ''.
    final resolvedConversationId = await _controller.createConversation(
      conversationId: conversationId,
      userId: userId,
    );
    if (_controller._abortSendWithoutConversation(resolvedConversationId)) {
      return;
    }

    // Throws when permission is denied or a picker is already open.
    List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'txt'],
      );
    } catch (e, st) {
      IsmChatLog.error('Document picker failed: $e', st);
      return;
    }

    if (picked.isNotEmpty) {
      final files = IsmChatUtility.clampOutboundPickerSelection(picked);
      if (files.length == 1) {
        await _sendPickedDocumentFile(
          conversationId: resolvedConversationId,
          file: files.first,
        );
      } else {
        await _sendMultiplePickedDocuments(
          conversationId: resolvedConversationId,
          files: files,
        );
      }
    }
  }

  /// Uploads several documents and sends one [AttachmentMessage:Multiple].
  Future<void> _sendMultiplePickedDocuments({
    required String conversationId,
    required List<PlatformFile> files,
  }) async {
    if (_controller.isreplying) {
      for (final file in files) {
        await _sendPickedDocumentFile(
          conversationId: conversationId,
          file: file,
        );
      }
      return;
    }

    for (final file in files) {
      final fileBytes = await _pickedFileByteLength(file);
      final allowed =
          await IsmChatStorageQuotaGuard.ensureAttachmentSizeAllowed(
        fileBytes: fileBytes,
      );
      if (!allowed) {
        return;
      }
    }

    final sentAt = DateTime.now().millisecondsSinceEpoch;
    final localAttachments = <AttachmentModel>[];
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      // Web keeps the file as bytes; devices keep its path.
      final bytes = kIsWeb ? await _pickedFileBytes(file) : null;
      final mediaId = '${sentAt}_$i';
      localAttachments.add(
        AttachmentModel(
          attachmentType: IsmChatMediaType.file,
          size: bytes?.length ?? await _pickedFileByteLength(file),
          name: file.name,
          // Real MIME, not the bare extension. Web reads mimeType with mediaType 3.
          mimeType: mimeTypeForAttachmentExtension(
            file.extension,
            mediaType: IsmChatMediaType.file,
          ),
          mediaUrl: bytes?.toString() ?? file.path,
          mediaId: mediaId,
          extension: file.extension,
        ),
      );
    }

    // Same wire rule as photos: body is the caption, or this placeholder.
    const multipleBody = 'AttachmentMessage:Multiple';
    final caption = IsmChatUtility.resolveOutboundMediaCaption(
      composerText: _controller.chatInputController.text,
    );
    final body = caption.isNotEmpty ? caption : multipleBody;
    if (caption.isNotEmpty) {
      _controller.chatInputController.clear();
    }
    final documentMessage = IsmChatMessageModel(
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
      notificationBody: 'Documents',
      metaData: IsmChatMetaData(
        messageSentAt: sentAt,
        isDownloaded: true,
        caption: IsmChatUtility.outboundAttachmentCaptionMeta(caption),
      ),
    );

    // Composed inside a thread? Stamp the echo so the row, the pending
    // save and the API call agree; no-op for channel sends.
    IsmChatThreadCoordinator.stampThreadTarget(
      documentMessage,
      _controller.threadSendTarget,
    );
    _controller.addLocalOutgoingRow(documentMessage);
    unawaited(_controller.scrollDown());

    // Held before the pending save, so a flush cannot send it as well.
    final releaseSend =
        IsmChatInFlightSends.hold(documentMessage.conversationId, sentAt);
    try {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(documentMessage, IsmChatDbBox.pending);
        _controller.updateLastMessagOnCurrentTime(documentMessage);
      }

      final notificationTitle =
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '';

      final outgoingAttachments = <Map<String, dynamic>>[];
      // One progress for all the files, sized up front.
      final upload = IsmChatUploads.begin(sentAt)
        ..expect(
          localAttachments.fold<int>(0, (sum, a) => sum + (a.size ?? 0)),
        );
      try {
        for (var i = 0; i < files.length; i++) {
          final file = files[i];
          final map = await _uploadDocumentAttachmentMap(
            conversationId: conversationId,
            file: file,
            mediaId: localAttachments[i].mediaId ?? '${sentAt}_$i',
            upload: upload,
          );
          if (map == null || upload.isCancelled) {
            _markMultipleDocumentUploadFailed(sentAt);
            return;
          }
          outgoingAttachments.add(map);
        }
      } finally {
        // The files are up; posting the message can no longer be cancelled.
        IsmChatUploads.end(upload);
      }

      await _controller.sendMessage(
        body: body,
        conversationId: conversationId,
        createdAt: sentAt,
        deviceId: documentMessage.deviceId ?? '',
        messageType: documentMessage.messageType?.value ?? 0,
        notificationBody: IsmChatStrings.sentDoc,
        notificationTitle: notificationTitle,
        attachments: outgoingAttachments,
        customType: IsmChatCustomMessageType.multipleAttachments.value,
        metaData: documentMessage.metaData,
        isBroadcast: _controller.isBroadcast,
        localEcho: documentMessage,
      );
      _clearMultipleDocumentUploadState(sentAt);
    } finally {
      releaseSend();
    }
  }

  void _clearMultipleDocumentUploadState(int createdAt) {
    _controller.mutateLocalRow(createdAt, (current) {
      if (current.isUploading != true) {
        return false;
      }
      current.isUploading = false;
      return true;
    });
  }

  void _markMultipleDocumentUploadFailed(int createdAt) {
    if (IsmChatUploads.of(createdAt)?.isCancelled == true) {
      unawaited(_controller._discardCancelledUpload(createdAt));
      return;
    }
    _controller.mutateLocalRow(createdAt, (current) {
      current
        ..isUploading = false
        ..isInvalidMessage = true
        ..messageId = '';
      return true;
    });
  }

  /// True for a picked PDF. Word and Excel must not be opened with pdfx.
  bool _pickedDocumentIsPdf(PlatformFile file) {
    final extension = (file.extension ?? '').toLowerCase().replaceAll('.', '');
    if (extension.isNotEmpty) return extension == 'pdf';
    return file.name.toLowerCase().endsWith('.pdf');
  }

  /// JPEG badge for Word, Excel, and plain text.
  ///
  /// Web's Doc payload uses `thumbnailUrl` ending in `{mediaId}-thumb.jpg`,
  /// not the document URL. Reuse this for both the single-file and
  /// multi-file upload paths.
  Uint8List _officeDocumentThumbnailJpeg(PlatformFile file) {
    final extension =
        (file.extension ?? file.name.split('.').last).toLowerCase();
    final isExcel = extension == 'xls' || extension == 'xlsx';
    final isTxt = extension == 'txt';
    final canvas = img.Image(width: 640, height: 360);
    if (isTxt) {
      img.fill(canvas, color: img.ColorRgb8(244, 246, 248));
      img.drawString(
        canvas,
        'TXT',
        font: img.arial48,
        color: img.ColorRgb8(87, 109, 126),
      );
    } else {
      img.fill(
        canvas,
        color:
            isExcel ? img.ColorRgb8(33, 115, 70) : img.ColorRgb8(43, 87, 154),
      );
      // x and y omitted so the label is centered.
      img.drawString(
        canvas,
        isExcel ? 'XLS' : 'DOC',
        font: img.arial48,
        color: img.ColorRgb8(255, 255, 255),
      );
    }
    return Uint8List.fromList(img.encodeJpg(canvas, quality: 85));
  }

  /// First-page image for a PDF. Returns null for Word and Excel.
  ///
  /// `extension` is the image format (`png`). Name the upload
  /// `{mediaId}-thumb.{extension}`. Do not use the format's `toString()`:
  /// that gave every PDF thumbnail the same name, `PdfPageImageFormat.png`.
  Future<({Uint8List bytes, String extension})?> _renderPdfPageThumbnail(
    PlatformFile file,
    Uint8List bytes,
  ) async {
    final document = kIsWeb
        ? await PdfDocument.openData(bytes)
        : await PdfDocument.openFile(file.path ?? '');
    final page = await document.getPage(1);
    final pdfImage = await page.render(
      width: page.width,
      height: page.height,
      backgroundColor: '#ffffff',
    );
    await page.close();
    await document.close();
    final thumbnailBytes = pdfImage?.bytes;
    if (thumbnailBytes == null || thumbnailBytes.isEmpty) return null;
    return (
      bytes: thumbnailBytes,
      extension: pdfImage?.format.name ?? 'png',
    );
  }

  /// Presigned upload for one document; returns API attachment map.
  Future<Map<String, dynamic>?> _uploadDocumentAttachmentMap({
    required String conversationId,
    required PlatformFile file,
    required String mediaId,
    IsmChatUpload? upload,
  }) async {
    try {
      final source = await _documentUploadSource(file);
      final isPdf = _pickedDocumentIsPdf(file);
      // pdfx throws on docx/xlsx. Office files get a JPEG, same role as
      // web's `{mediaId}-thumb.jpg`.
      final pdfThumbnail = isPdf
          ? await _renderPdfPageThumbnail(file, _pdfRenderBytes(source.bytes))
          : null;
      final thumbnailBytes = pdfThumbnail?.bytes ??
          (isPdf ? Uint8List(0) : _officeDocumentThumbnailJpeg(file));
      final thumbnailNameWithExtension =
          '$mediaId-thumb.${pdfThumbnail?.extension ?? 'jpg'}';
      final nameWithExtension = file.name;

      PresignedUrlModel? presignedUrlModel;
      SameNameUploadOutcome? mediaOutcome;
      var forceUploadOnMessage = false;
      final presignConversationType = _controller.isBroadcast ? 1 : 0;
      if (_controller.isBroadcast) {
        presignedUrlModel = await _controller.commonController.getPresignedUrl(
          isLoading: false,
          mediaExtension: file.extension ?? (isPdf ? 'pdf' : ''),
          userIdentifier:
              IsmChatConfig.communicationConfig.userConfig.userEmail ?? '',
          body: source.body,
          upload: upload,
        );
      } else {
        final outcome =
            await _controller.commonController.postMediaUrlWithSameNameHandling(
          conversationId: conversationId,
          nameWithExtension: nameWithExtension,
          mediaType: IsmChatMediaType.file.value,
          mediaId: mediaId,
          body: source.body,
          upload: upload,
          isLoading: false,
          conversationType: presignConversationType,
        );
        if (outcome == null || outcome.cancelled) {
          return null;
        }
        mediaOutcome = outcome;
        presignedUrlModel = outcome.presigned;
        forceUploadOnMessage = outcome.forceUploadOnMessage;
      }

      var mediaUrlPath = presignedUrlModel?.mediaUrl ?? '';
      final resolvedMediaId = _controller.isBroadcast
          ? mediaId
          : mediaOutcome?.resolveOutgoingMediaId(clientMediaId: mediaId) ??
              presignedUrlModel?.mediaId ??
              '';

      if (mediaUrlPath.isEmpty || resolvedMediaId.isEmpty) {
        return null;
      }

      // Broadcast: getPresignedUrl has already uploaded the file (it used
      // to be uploaded a second time here).

      var thumbnailUrlPath = '';
      if (thumbnailBytes.isNotEmpty) {
        if (!_controller.isBroadcast &&
            mediaOutcome != null &&
            mediaOutcome.isReshareExistingFile &&
            (presignedUrlModel?.thumbnailUrl?.isNotEmpty ?? false)) {
          thumbnailUrlPath = presignedUrlModel!.thumbnailUrl!;
        } else {
        PresignedUrlModel? thumbPresigned;
        if (_controller.isBroadcast) {
          thumbPresigned = await _controller.commonController.getPresignedUrl(
            isLoading: false,
            mediaExtension: thumbnailNameWithExtension.split('.').last,
            userIdentifier:
                IsmChatConfig.communicationConfig.userConfig.userEmail ?? '',
            bytes: thumbnailBytes,
            upload: upload,
          );
          thumbnailUrlPath = thumbPresigned?.mediaUrl ?? '';
        } else {
          final thumbOutcome = await _controller.commonController
              .postMediaUrlWithSameNameHandling(
            conversationId: conversationId,
            nameWithExtension: thumbnailNameWithExtension,
            mediaType: IsmChatMediaType.image.value,
            mediaId: mediaId,
            bytes: thumbnailBytes,
            upload: upload,
            isLoading: false,
            isUpdateThumbnail: true,
            conversationType: presignConversationType,
          );
          if (thumbOutcome == null || thumbOutcome.cancelled) {
            return null;
          }
          thumbPresigned = thumbOutcome.presigned;
          thumbnailUrlPath = thumbPresigned?.thumbnailUrl ?? '';
        }
        }
      }

      // Web always sends an Images/*.jpg thumbnail. Do not fall back to the
      // .doc/.xls URL; that attachment is rejected.
      if (!isPdf && thumbnailUrlPath.isEmpty) {
        return null;
      }

      return {
        'mediaId': resolvedMediaId,
        'mediaUrl': mediaUrlPath,
        'thumbnailUrl':
            thumbnailUrlPath.isNotEmpty ? thumbnailUrlPath : mediaUrlPath,
        'mediaType': IsmChatMediaType.file.value,
        'nameWithExtension': nameWithExtension,
        'name': nameWithExtension,
        'mimeType': mimeTypeForAttachmentExtension(
          file.extension,
          mediaType: IsmChatMediaType.file,
        ),
        'extension': file.extension ?? (isPdf ? 'pdf' : ''),
        'size': source.body.length,
        // 3 = doc. 0 is image and must not be sent for a document.
        'attachmentType': IsmChatMediaType.file.value,
        if (forceUploadOnMessage) 'forceUpload': true,
      };
    } catch (e, st) {
      IsmChatLog.error(e, st);
      return null;
    }
  }

  /// Builds and uploads one picked document as a chat message.
  Future<void> _sendPickedDocumentFile({
    required String conversationId,
    required PlatformFile file,
  }) async {
    final source = await _documentUploadSource(file);
    final fileBytes = source.body.length;
    final allowed = await IsmChatStorageQuotaGuard.ensureAttachmentSizeAllowed(
      fileBytes: fileBytes,
    );
    if (!allowed) return;

    final sentAt = DateTime.now().millisecondsSinceEpoch;
    final mediaId = sentAt.toString();
    final isPdf = _pickedDocumentIsPdf(file);
    final pdfThumbnail = isPdf
        ? await _renderPdfPageThumbnail(file, _pdfRenderBytes(source.bytes))
        : null;
    final thumbnailBytes = pdfThumbnail?.bytes ??
        (isPdf ? null : _officeDocumentThumbnailJpeg(file));
    final thumbnailNameWithExtension =
        '$mediaId-thumb.${pdfThumbnail?.extension ?? 'jpg'}';
    final thumbnailMediaId = mediaId;
    final nameWithExtension = file.name;

    final documentMessage = IsmChatMessageModel(
      body: nameWithExtension,
      conversationId: conversationId,
      senderInfo: _controller.currentUser,
      customType: _controller.isreplying
          ? IsmChatCustomMessageType.reply
          : IsmChatCustomMessageType.file,
      attachments: [
        AttachmentModel(
          attachmentType: IsmChatMediaType.file,
          thumbnailUrl: thumbnailBytes?.toString(),
          size: fileBytes,
          name: nameWithExtension,
          mimeType: mimeTypeForAttachmentExtension(
            file.extension,
            mediaType: IsmChatMediaType.file,
          ),
          mediaUrl: source.bytes?.toString() ?? file.path,
          mediaId: mediaId,
          extension: file.extension,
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
      metaData: IsmChatMetaData(
        messageSentAt: sentAt,
        isDownloaded: true,
        replyMessage: _controller.isreplying
            ? IsmChatReplyMessageModel(
                forMessageType: IsmChatCustomMessageType.file,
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
      documentMessage,
      _controller.threadSendTarget,
    );
    _controller.addLocalOutgoingRow(documentMessage);
    unawaited(_controller.scrollDown());
    _controller.isreplying = false;

    // Held before the pending save, so a flush cannot send it as well.
    final releaseSend =
        IsmChatInFlightSends.hold(documentMessage.conversationId, sentAt);
    try {
      if (!_controller.isBroadcast) {
        await IsmChatConfig.dbWrapper
            ?.saveMessage(documentMessage, IsmChatDbBox.pending);
        _controller.updateLastMessagOnCurrentTime(documentMessage);
      }

      final notificationTitle =
          IsmChatConfig.communicationConfig.userConfig.userName ??
              _controller.conversationController.userDetails?.userName ??
              '';
      // Note: ismPostMediaUrl is provided by send_message_media mixin
      await _controller.ismPostMediaUrl(
        imageAndFile: false,
        body: source.body,
        createdAt: sentAt,
        ismChatChatMessageModel: documentMessage,
        mediaId: mediaId,
        mediaType: IsmChatMediaType.file.value,
        nameWithExtension: nameWithExtension,
        notificationBody: IsmChatStrings.sentDoc,
        notificationTitle: notificationTitle,
        thumbnailNameWithExtension: thumbnailNameWithExtension,
        thumbnailMediaId: thumbnailMediaId,
        thumbnailBytes: thumbnailBytes,
        thumbanilMediaType: IsmChatMediaType.image.value,
        skipThumbnail: thumbnailBytes == null || thumbnailBytes.isEmpty,
      );
    } finally {
      releaseSend();
    }
  }
}
