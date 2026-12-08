part of '../chat_page_controller.dart';
// coverage:ignore-file
// Image picker, cropper, painter, gal and share_plus have no VM implementation.

/// Media operations mixin for IsmChatPageController.
///
/// This mixin handles media selection, image editing, cropping, painting,
/// and media sharing/saving operations.
mixin IsmChatPageMediaOperationsMixin on GetxController {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  void _cancelInFlightMediaProcessing() {
    _controller.mediaProcessingGeneration++;
    _controller.isProcessingMedia = false;
  }

  /// Gets media from gallery or file picker.
  void getMedia() async {
    _cancelInFlightMediaProcessing();
    _controller.webMedia.clear();
    _controller.assetsIndex = 0;

    final result = await IsmChatUtility.pickMedia(
      ImageSource.gallery,
      isVideoAndImage: true,
    );

    final picked = IsmChatUtility.clampOutboundPickerSelection(
      result.whereType<XFile>().toList(),
    );
    if (picked.isEmpty) return;
    if (IsmChatResponsive.isWeb(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context)) {
      final generation = _controller.mediaProcessingGeneration;
      _controller
        ..isProcessingMedia = true
        ..mediaAssetsTotal = picked.length;
      IsmChatUtility.showLoader();
      for (var x in picked) {
        if (generation != _controller.mediaProcessingGeneration) {
          break;
        }
        final bytes = await x?.readAsBytes();
        final name = IsmChatUtility.resolveOutboundPresignFileName(
          pickerName: x?.name,
          path: x?.path,
          fileBytes: bytes,
        );
        final extension = name.contains('.')
            ? name.split('.').last
            : x?.name.split('.').last;
        final dataSize = IsmChatUtility.formatBytes(bytes?.length ?? 0);
        final platformFile = IsmchPlatformFile(
          name: name,
          size: bytes?.length,
          bytes: bytes,
          path: x?.path,
          extension: extension,
        );
        if (IsmChatConstants.videoExtensions.contains(extension)) {
          try {
            IsmChatLog(
                'Generating thumbnail for video: ${x?.name}, size: ${bytes?.length} bytes');
            final thumbnailBytes =
                await IsmChatBlob.getVideoThumbnailBytesWithPackage(
                    bytes ?? Uint8List(0));
            IsmChatLog(
                'Thumbnail generation result: ${thumbnailBytes?.length ?? 0} bytes');

            // Always add the video, even if thumbnail fails
            platformFile.thumbnailBytes = thumbnailBytes ?? Uint8List(0);
            _controller.webMedia.add(
              WebMediaModel(
                isVideo: true,
                platformFile: platformFile,
                dataSize: dataSize,
              ),
            );
            IsmChatLog('Video added to webMedia successfully');
          } catch (e) {
            IsmChatLog('Error in video thumbnail generation: $e');
            // Fallback: add video without thumbnail if thumbnail generation fails
            platformFile.thumbnailBytes = Uint8List(0);
            _controller.webMedia.add(
              WebMediaModel(
                isVideo: true,
                platformFile: platformFile,
                dataSize: dataSize,
              ),
            );
            IsmChatLog('Video added to webMedia with fallback (no thumbnail)');
          }
        } else {
          _controller.webMedia.add(
            WebMediaModel(
              isVideo: false,
              platformFile: platformFile,
              dataSize: dataSize,
            ),
          );
        }
        await Future<void>.delayed(Duration.zero);
      }
      if (generation == _controller.mediaProcessingGeneration) {
        _controller.isProcessingMedia = false;
      }
      IsmChatUtility.closeLoader();
    } else if (IsmChatResponsive.isMobile(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context)) {
      await IsmChatRoute.goToRoute(IsmChatGalleryAssetsView(
        mediaXFile: picked,
      ));
    }
  }

  /// Opens photos / videos picked in the inline attachment gallery
  /// ([AttachmentConfig.showInlineGallery]) in the media preview, like a
  /// system-picker pick ([getMedia]).
  Future<void> openInlineGalleryAssets(List<XFile> files) async {
    _cancelInFlightMediaProcessing();
    _controller.webMedia.clear();
    _controller.assetsIndex = 0;
    final picked = IsmChatUtility.clampOutboundPickerSelection(files);
    if (picked.isEmpty) return;
    await IsmChatRoute.goToRoute(IsmChatGalleryAssetsView(mediaXFile: picked));
  }

  /// Selects assets from the gallery.
  Future<void> selectAssets(List<XFile?> assetList) async {
    _controller.textEditingController.clear();
    _controller.webMedia.clear();
    _controller.assetsIndex = 0;
    final clampedAssets = IsmChatUtility.clampOutboundPickerSelection(
      assetList.whereType<XFile>().toList(),
    );
    final generation = _controller.mediaProcessingGeneration;
    _controller
      ..isProcessingMedia = true
      ..mediaAssetsTotal = clampedAssets.length;
    try {
      for (var file in clampedAssets) {
        if (generation != _controller.mediaProcessingGeneration) {
          return;
        }
        final bytes = await file.readAsBytes();
        final name = IsmChatUtility.resolveOutboundPresignFileName(
          pickerName: file.name,
          path: file.path,
          fileBytes: bytes,
        );
        final extension = name.contains('.')
            ? name.split('.').last
            : file.name.split('.').last;
      final dataSize = IsmChatUtility.formatBytes(bytes.length);
      final platformFile = IsmchPlatformFile(
        name: name,
        size: bytes.length,
        bytes: bytes,
        path: file.path,
        extension: extension,
      );
      if (IsmChatConstants.videoExtensions.contains(extension)) {
        try {
          IsmChatLog(
              'Generating thumbnail for video: $name, size: ${bytes.length} bytes');
          final thumbnailBytes =
              await IsmChatBlob.getVideoThumbnailBytesWithPackage(bytes);
          IsmChatLog(
              'Thumbnail generation result: ${thumbnailBytes?.length ?? 0} bytes');
          // IsmChatLog('Raw thumbnail bytes: ${thumbnailBytes?.take(50).toList() ?? []}'); // Commented out to avoid byte spam
          platformFile.thumbnailBytes = thumbnailBytes ?? Uint8List(0);
          _controller.webMedia.add(
            WebMediaModel(
              isVideo: true,
              platformFile: platformFile,
              dataSize: dataSize,
            ),
          );
          IsmChatLog('Video added to webMedia successfully');
        } catch (e) {
          IsmChatLog('Error in video thumbnail generation: $e');
          platformFile.thumbnailBytes = Uint8List(0);
          _controller.webMedia.add(
            WebMediaModel(
              isVideo: true,
              platformFile: platformFile,
              dataSize: dataSize,
            ),
          );
          IsmChatLog('Video added to webMedia with fallback (no thumbnail)');
        }
      } else {
        _controller.webMedia.add(
          WebMediaModel(
            isVideo: false,
            platformFile: platformFile,
            dataSize: dataSize,
          ),
        );
      }
        await Future<void>.delayed(Duration.zero);
      }
    } finally {
      if (generation == _controller.mediaProcessingGeneration) {
        _controller.isProcessingMedia = false;
      }
    }
  }

  /// Updates gallery image at the specified index.
  Future<void> updateGalleryImage({
    required XFile file,
    required int selectedIndex,
  }) async {
    IsmChatUtility.showLoader();
    final bytes = await file.readAsBytes();
    final fileSize = IsmChatUtility.formatBytes(
      int.parse(bytes.length.toString()),
    );
    final String name;
    if (kIsWeb) {
      name = '${DateTime.now().millisecondsSinceEpoch}.png';
    } else {
      final existing =
          _controller.webMedia[selectedIndex].platformFile.name?.trim() ?? '';
      name = IsmChatUtility.shouldPreservePresignNameOnGalleryEdit(existing)
          ? existing
          : IsmChatUtility.resolveOutboundPresignFileName(
              pickerName: file.name,
              path: file.path,
              extension: 'png',
              fileBytes: bytes,
            );
    }
    final extension = name.split('.').last;
    _controller.webMedia[selectedIndex] = WebMediaModel(
      dataSize: fileSize,
      isVideo: false,
      platformFile: IsmchPlatformFile(
        name: name,
        bytes: bytes,
        path: file.path,
        size: bytes.length,
        extension: extension,
      ),
    );
    IsmChatUtility.closeLoader();
  }

  /// Crops an image.
  Future<void> cropImage({
    required String url,
    bool forGalllery = false,
    int selectedIndex = 0,
  }) async {
    final croppedFile = await ImageCropper().cropImage(
      sourcePath: url,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 100,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Cropper',
          toolbarColor: Colors.black,
          toolbarWidgetColor: Colors.white,
          initAspectRatio: CropAspectRatioPreset.original,
          lockAspectRatio: false,
        ),
        IOSUiSettings(
          title: 'Cropper',
        ),
      ],
    );
    if (croppedFile != null) {
      if (forGalllery) {
        await _controller.updateGalleryImage(
            file: XFile(croppedFile.path), selectedIndex: selectedIndex);
      } else {
        await _controller.updateImage(XFile(croppedFile.path));
      }
    }
  }

  /// Paints an image.
  Future<void> paintImage({
    required String url,
    bool forGalllery = false,
    int selectedIndex = 0,
  }) async {
    final file = await IsmChatRoute.goToRoute<XFile>(
      IsmChatImagePaintView(
        file: XFile(url),
      ),
    );

    if (file == null) return;
    if (forGalllery) {
      await _controller.updateGalleryImage(
          file: XFile(file.path), selectedIndex: selectedIndex);
    } else {
      await _controller.updateImage(XFile(file.path));
    }
  }

  /// Updates the image file.
  Future<void> updateImage(XFile file) async {
    IsmChatUtility.showLoader();
    var bytes = await file.readAsBytes();
    bytes = await FlutterImageCompress.compressWithList(
      bytes,
      quality: 60,
    );
    final fileSize = IsmChatUtility.formatBytes(
      int.parse(bytes.length.toString()),
    );
    final String name;
    if (kIsWeb) {
      name = '${DateTime.now().millisecondsSinceEpoch}.png';
    } else {
      final existing = _controller.webMedia.isNotEmpty
          ? (_controller.webMedia.first.platformFile.name?.trim() ?? '')
          : '';
      name = IsmChatUtility.shouldPreservePresignNameOnGalleryEdit(existing)
          ? existing
          : IsmChatUtility.resolveOutboundPresignFileName(
              pickerName: file.name,
              path: file.path,
              extension: 'png',
              fileBytes: bytes,
            );
    }
    final extension = name.split('.').last;
    _controller.webMedia
      ..clear()
      ..add(
        WebMediaModel(
          dataSize: fileSize,
          isVideo: false,
          platformFile: IsmchPlatformFile(
            name: name,
            bytes: bytes,
            path: file.path,
            size: bytes.length,
            extension: extension,
          ),
        ),
      );
    IsmChatUtility.closeLoader();
  }

  /// Shares media from a message.
  Future<void> shareMedia(IsmChatMessageModel message) async {
    final attachment = message.attachments?.firstOrNull;
    final mediaUrl = attachment?.mediaUrl ?? '';
    if (mediaUrl.isEmpty) return;
    // A download / file / share failure used to leave the (non-dismissible)
    // loader up and throw unhandled.
    var loaderOpen = true;
    IsmChatUtility.showLoader();
    try {
      final name = (attachment?.name ?? '').trim();
      final path = await IsmChatUtility.makeDirectoryWithUrl(
        urlPath: mediaUrl,
        fileName: name.isNotEmpty
            ? name
            : '${message.sentAt}.${attachment?.extension ?? 'bin'}',
      );
      IsmChatUtility.closeLoader();
      loaderOpen = false;
      if (path.path.isEmpty) return;
      final result = await SharePlus.instance.share(ShareParams(
        files: [XFile(path.path)],
      ));
      if (result.status == ShareResultStatus.success) {
        IsmChatUtility.showToast('Share your media');
        IsmChatLog.success('File shared: ${result.status}');
        IsmChatRoute.goBack();
      }
    } catch (e, st) {
      IsmChatLog.error('Sharing media failed: $e', st);
    } finally {
      if (loaderOpen) IsmChatUtility.closeLoader();
    }
  }

  /// Selection bar "Share": shares the selected messages through the system
  /// sheet (text bodies joined by newlines, media as files), oldest first,
  /// then leaves selection mode.
  Future<void> shareSelectedMessages() async {
    final messages = List<IsmChatMessageModel>.from(_controller.selectedMessage)
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
    if (messages.isEmpty) return;
    var loaderOpen = true;
    IsmChatUtility.showLoader();
    try {
      final texts = <String>[];
      final files = <XFile>[];
      for (final message in messages) {
        final media = (message.attachments ?? const <AttachmentModel>[])
            .where((a) => (a.mediaUrl ?? '').isNotEmpty)
            .toList();
        if (media.isEmpty) {
          final body = message.body.trim();
          if (body.isNotEmpty) texts.add(body);
          continue;
        }
        for (final attachment in media) {
          final name = (attachment.name ?? '').trim();
          final path = await IsmChatUtility.makeDirectoryWithUrl(
            urlPath: attachment.mediaUrl!,
            fileName: name.isNotEmpty
                ? name
                : '${message.sentAt}.${attachment.extension ?? 'bin'}',
          );
          if (path.path.isNotEmpty) files.add(XFile(path.path));
        }
      }
      IsmChatUtility.closeLoader();
      loaderOpen = false;
      if (texts.isEmpty && files.isEmpty) return;
      final result = await SharePlus.instance.share(ShareParams(
        text: texts.isEmpty ? null : texts.join('\n'),
        files: files.isEmpty ? null : files,
      ));
      if (result.status == ShareResultStatus.success) {
        _controller.exitMessageSelection();
      }
    } catch (e, st) {
      IsmChatLog.error('Sharing selected messages failed: $e', st);
    } finally {
      if (loaderOpen) IsmChatUtility.closeLoader();
    }
  }

  /// Saves media from a message to device.
  Future<void> saveMedia(IsmChatMessageModel message) async {
    await WidgetsBinding.instance.endOfFrame;

    final attachment = message.attachments?.firstOrNull;
    if (attachment == null) return;

    final extension = (attachment.extension ?? '').toLowerCase();
    final mimeType = (attachment.mimeType ?? '').toLowerCase();
    final isVideoMessage = message.customType == IsmChatCustomMessageType.video ||
        attachment.attachmentType == IsmChatMediaType.video;
    final isImageMessage = message.customType == IsmChatCustomMessageType.image ||
        attachment.attachmentType == IsmChatMediaType.image ||
        attachment.attachmentType == IsmChatMediaType.gif;
    final isAudioMessage = message.customType == IsmChatCustomMessageType.audio ||
        attachment.attachmentType == IsmChatMediaType.audio;
    // Message/attachment type wins over extension overlap (e.g. mp4 is in both lists).
    final isVideo = isVideoMessage ||
        mimeType.startsWith('video/') ||
        (!isAudioMessage &&
            !isImageMessage &&
            IsmChatConstants.videoExtensions.contains(extension));
    final isImage = isImageMessage ||
        mimeType.startsWith('image/') ||
        (!isAudioMessage &&
            !isVideoMessage &&
            IsmChatConstants.imageExtensions.contains(extension));
    final isAudio = isAudioMessage ||
        mimeType.startsWith('audio/') ||
        (!isVideoMessage &&
            !isImageMessage &&
            IsmChatConstants.audioExtensions.contains(extension));
    final isGalleryMedia = !isAudio && (isVideo || isImage);
    final resolvedExtension = extension.isNotEmpty
        ? extension
        : isVideo
            ? 'mp4'
            : 'jpg';
    final mediaUrl = attachment.mediaUrl ?? '';

    var showedLoader = false;
    try {
      if (!isGalleryMedia) {
        final isNetwork = mediaUrl.isValidUrl;
        if (isNetwork) {
          IsmChatUtility.showLoader();
          showedLoader = true;
        }

        await IsmChatUtility.saveFileToDevice(
          url: mediaUrl,
          fileName: IsmChatUtility.resolveSaveFileName(
            fileName: attachment.name ?? '',
            url: mediaUrl,
            extension: extension,
          ),
        );
        return;
      }

      final toAlbum = !isVideo || kIsWeb || !Platform.isAndroid;
      final hasGalleryAccess = await IsmChatUtility.requestForGallery(
        toAlbum: toAlbum,
      );
      if (!hasGalleryAccess) {
        IsmChatUtility.showToast('Gallery permission required');
        return;
      }

      IsmChatUtility.showLoader();
      showedLoader = true;

      if (mediaUrl.isValidUrl) {
        await IsmChatUtility.downloadMediaFromNetworkPath(
          url: mediaUrl,
          isVideo: isVideo,
          fileName: attachment.name ?? '',
          extension: resolvedExtension,
          downloadProgrees: (_) {},
        );
      } else {
        await IsmChatUtility.downloadMediaFromLocalPath(
          url: mediaUrl,
          isVideo: isVideo,
        );
      }
    } catch (e, st) {
      IsmChatLog.error('saveMedia error: $e', st);
      IsmChatUtility.showToast('Unable to save media');
    } finally {
      if (showedLoader) {
        IsmChatUtility.closeLoader();
      }
    }
  }
}
