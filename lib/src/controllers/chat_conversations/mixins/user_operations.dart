part of '../chat_conversations_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// User operations mixin for IsmChatConversationsController.
///
/// This mixin contains methods related to user data management, profile updates,
/// image uploads, and user blocking/unblocking operations.
mixin IsmChatConversationsUserOperationsMixin on GetxController {
  /// Gets the controller instance.
  IsmChatConversationsController get _controller =>
      this as IsmChatConversationsController;

  /// Applies unblock changes locally so UI reflects immediately.
  ///
  /// Why this exists:
  /// - Some app flows trigger unblock from outside the chat page (e.g. settings).
  /// - `ChatPage` derives "blocked" state from `blockUsers`, `messagingDisabled`,
  ///   and block/unblock banner rows in local messages (Option A).
  /// - If we only call the API and refresh the block list later, the user can
  ///   navigate to chat before the async refresh finishes and still see the
  ///   blocked banner / disabled input.
  Future<void> _applyUnblockLocally(String opponentId) async {
    if (opponentId.isEmpty) return;

    // 1) Update in-memory block list immediately.
    final updatedBlockUsers = List<UserDetails>.from(_controller.blockUsers)
      ..removeWhere((u) => u.userId == opponentId);
    _controller.blockUsers = updatedBlockUsers;

    // 2) Update cached conversation so "messagingDisabled" and banner state reset.
    // ConversationId resolution:
    // - Primary: in-memory conversations list (fast).
    // - Fallback: local DB scan (settings/unblock can happen before conversations load).
    var conversationId = _controller.getConversationId(opponentId);
    if (conversationId.isEmpty) {
      final local = await IsmChatConfig.dbWrapper?.getAllConversations();
      final match = (local ?? const <IsmChatConversationModel>[])
          .cast<IsmChatConversationModel?>()
          .firstWhere(
            (c) => c?.opponentDetails?.userId == opponentId,
            orElse: () => null,
          );
      conversationId = match?.conversationId ?? '';
    }
    if (conversationId.isEmpty) return;

    // Persists messagingDisabled=false and removes banner rows in the local DB.
    await IsmChatBlockUnblockCoordinator.applyUnblock(
      conversationId: conversationId,
      syncServerMetadataClear: true,
    );

    // Patch in-memory conversation only — do not call [updateLocalConversation]
    // here. That path is for switching chats and used to clear messages /
    // re-save the conversation, which briefly showed the empty chat placeholder
    // after unblock before messages reloaded from DB/API.
    if (_controller.currentConversationId == conversationId &&
        _controller.currentConversation != null) {
      final updated = _controller.currentConversation!.copyWith(
        messagingDisabled: false,
        metaData: _controller.currentConversation!.metaData
            ?.copyWith(blockedMessage: null),
      );
      _controller.currentConversation = updated;
      if (IsmChatUtility.chatPageControllerRegistered) {
        final chatPage = IsmChatUtility.chatPageController;
        if (chatPage.conversation?.conversationId == conversationId) {
          chatPage.conversation = chatPage.conversation?.copyWith(
            messagingDisabled: false,
            metaData: chatPage.conversation?.metaData
                ?.copyWith(blockedMessage: null),
          );
        }
      }
    }
    _controller.update();

    await IsmChatBlockUnblockCoordinator.refreshChatPageIfOpen(conversationId);
  }

  /// Fetches user data from the server and updates the local database.
  ///
  /// `isLoading`: Indicates if loading should be shown.
  Future<void> getUserData({bool isLoading = false}) async {
    final user = await _controller.viewModel.getUserData(isLoading: isLoading);
    if (user != null) {
      _controller.userDetails = user;
      if (!kIsWeb) {
        if (_controller.userDetails?.metaData?.assetList?.isNotEmpty == true) {
          final assetList =
              _controller.userDetails?.metaData?.assetList?.toList() ?? [];
          final indexOfAsset = assetList
              .indexWhere((e) => e.values.first.srNoBackgroundAssset == 100);
          if (indexOfAsset != -1) {
            final pathName = assetList[indexOfAsset]
                    .values
                    .first
                    .imageUrl
                    ?.split('/')
                    .last ??
                '';
            final remoteUrl =
                assetList[indexOfAsset].values.first.imageUrl ?? '';
            // A failed download keeps the remote URL (the wallpaper still
            // loads from the network) instead of failing the whole profile
            // load.
            var localPath = remoteUrl;
            try {
              localPath = (await IsmChatUtility.makeDirectoryWithUrl(
                urlPath: remoteUrl,
                fileName: pathName,
              ))
                  .path;
            } catch (e, st) {
              IsmChatLog.error('Wallpaper download failed: $e', st);
            }
            final conversationId = assetList[indexOfAsset].keys.first;
            assetList[indexOfAsset] = {
              conversationId: IsmChatBackgroundModel(
                color: assetList[indexOfAsset].values.first.color,
                isImage: assetList[indexOfAsset].values.first.isImage,
                imageUrl: localPath,
                srNoBackgroundAssset:
                    assetList[indexOfAsset].values.first.srNoBackgroundAssset,
              )
            };
          }
          _controller.userDetails = _controller.userDetails?.copyWith(
              metaData: _controller.userDetails?.metaData
                  ?.copyWith(assetList: assetList));
        }
      }

      await IsmChatConfig.dbWrapper?.userDetailsBox.put(
          IsmChatStrings.userData, _controller.userDetails?.toJson() ?? '');
    }
  }

  /// Updates user data on the server.
  ///
  /// `userProfileImageUrl`: The URL of the user's profile image.
  ///  `userName`: The user's name.
  /// `userIdentifier`: The user's identifier.
  /// `metaData`: Additional metadata for the user.
  /// `isloading`: Indicates if loading should be shown.
  Future<void> updateUserData({
    String? userProfileImageUrl,
    String? userName,
    String? userIdentifier,
    Map<String, dynamic>? metaData,
    bool isloading = false,
  }) async {
    await _controller.viewModel.updateUserData(
      userProfileImageUrl: userProfileImageUrl,
      userName: userName,
      userIdentifier: userIdentifier,
      metaData: metaData,
      isloading: isloading,
    );
  }

  /// Updates the user's profile image.
  ///
  /// `source`: The source of the image to upload.
  void updateUserDetails(ImageSource source) async {
    IsmChatRoute.goBack();
    final imageUrl = await _controller.ismUploadImage(source);
    if (imageUrl.isNotEmpty) {
      await _controller.updateUserData(
        userProfileImageUrl: imageUrl,
        isloading: true,
      );
      await _controller.getUserData(
        isLoading: true,
      );
    }
  }

  /// Uploads an image and returns the URL of the uploaded image.
  ///
  /// `imageSource`: The source of the image to upload.
  Future<String> ismUploadImage(ImageSource imageSource) async {
    var file = await IsmChatUtility.pickMedia(imageSource);
    if (file.isEmpty) {
      return '';
    }

    Uint8List? bytes;
    String? extension;
    if (kIsWeb) {
      bytes = await file.first?.readAsBytes();
      extension = 'jpg';
    } else {
      bytes = await file.first?.readAsBytes();
      extension = file.first?.path.split('.').last;
    }
    return await _controller.getPresignedUrl(
      extension!,
      bytes!,
      true,
    );
  }

  /// Picks, crops, and uploads a group profile image.
  ///
  /// Returns the new media URL, or `null` when the user cancels pick/crop,
  /// dismisses the cropper, or upload fails. Callers must skip group profile
  /// API updates when this returns `null`.
  Future<String?> ismChangeImage(ImageSource imageSource) async {
    var file = await IsmChatUtility.pickMedia(imageSource);
    if (file.isEmpty || file.first == null) {
      return null;
    }

    final pickedFile = file.first!;
    final bytes = await pickedFile.readAsBytes();
    final fileExtension = pickedFile.path.split('.').last;
    final previousUrl = _controller.profileImage;
    await _controller.getPresignedUrl(fileExtension, bytes);
    final uploadedUrl = _controller.profileImage;
    if (uploadedUrl.isEmpty || uploadedUrl == previousUrl) {
      return null;
    }
    return uploadedUrl;
  }

  /// Retrieves a presigned URL for uploading media.
  ///
  ///  `mediaExtension`: The extension of the media file.
  ///  `bytes`: The bytes of the media file.
  ///  `isLoading`: Indicates if loading should be shown.
  Future<String> getPresignedUrl(
    String mediaExtension,
    Uint8List bytes, [
    bool isLoading = false,
    bool updateProfileImage = true,
  ]) async {
    final response = await _controller.commonController.getPresignedUrl(
        isLoading: isLoading,
        userIdentifier: _controller.userDetails?.userIdentifier ?? '',
        mediaExtension: mediaExtension,
        bytes: bytes);

    if (response == null) {
      return '';
    }
    final responseCode = await _controller.commonController.updatePresignedUrl(
      presignedUrl: response.presignedUrl,
      bytes: bytes,
      isLoading: isLoading,
    );
    if (responseCode == 200) {
      final mediaUrl = response.mediaUrl ?? '';
      if (updateProfileImage) {
        _controller.profileImage = mediaUrl;
      }
      return mediaUrl;
    }
    return '';
  }

  /// Unblocks a user based on their opponent ID
  ///
  /// `opponentId`: The ID of the user to unblock.
  /// `isLoading`: Indicates if loading should be shown.
  /// `fromUser` : Indicates if the unblock action is initiated by the user.
  Future<bool> unblockUser({
    required String opponentId,
    required bool isLoading,
    bool fromUser = false,
  }) async {
    final data = await _controller.viewModel.unblockUser(
      opponentId: opponentId,
      isLoading: isLoading,
    );
    if (data?.hasError ?? true) {
      return false;
    }
    // Apply local state changes immediately so UI doesn't show stale "blocked" state.
    await _applyUnblockLocally(opponentId);

    // Still refresh from server in background to keep everything consistent.
    unawaited(_controller.getBlockUser());
    // IsmChatUtility.showToast(IsmChatStrings.unBlockedSuccessfully);
    return true;
  }

  ///  Unblocks a user for web-based chat.
  ///
  /// `opponentId`: The ID of the user to unblock.
  void unblockUserForWeb(String opponentId) {
    if (IsmChatUtility.chatPageControllerRegistered) {
      var conversationId = _controller.getConversationId(opponentId);
      final chatPageController = IsmChatUtility.chatPageController;
      if (conversationId == chatPageController.conversation?.conversationId) {
        chatPageController.unblockUser(
          opponentId: opponentId,
          isLoading: false,
          userBlockOrNot: true,
        );
      }
    }
  }

  /// Retrieves a list of blocked users.
  ///
  /// `isLoading`: Indicates if loading should be shown.
  Future<List<UserDetails>> getBlockUser({bool isLoading = false}) async {
    final users = await _controller.viewModel.getBlockUser(
      skip: 0,
      limit: 20,
      isLoading: isLoading,
    );
    if (users != null) {
      _controller.blockUsers = users.users;
    } else {
      _controller.blockUsers = [];
    }
    return _controller.blockUsers;
  }
}
