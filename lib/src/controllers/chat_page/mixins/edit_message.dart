part of '../chat_page_controller.dart';

// coverage:ignore-file

/// Text edit (PATCH `/chat/message`) for the channel composer.
mixin IsmChatPageEditMessageMixin on GetxController {
  IsmChatPageController get _controller => this as IsmChatPageController;

  /// Enters edit mode: loads body into the channel composer.
  void beginEditMessage(IsmChatMessageModel message) {
    if (!message.canShowEditInFocusMenu) return;
    _controller
      ..isreplying = false
      ..replayMessage = null
      ..editingMessage = message
      ..isEditing = true
      ..chatInputController.value = TextEditingValue(
        text: message.editableComposerText,
        selection: TextSelection.collapsed(
          offset: message.editableComposerText.length,
        ),
      )
      ..showSendButton = true
      ..focusComposer()
      ..update();
  }

  void cancelEditMessage() {
    _controller
      ..isEditing = false
      ..editingMessage = null
      ..chatInputController.clear()
      ..showSendButton = false;
    _controller.update();
  }

  static List<String> textEditSearchableTags(String plainBody) => [
        IsmChatConstants.textMessageSearchTag,
        plainBody,
      ];

  String _encryptionIdForEdit(IsmChatMessageModel message) {
    final convId = message.conversationId ?? '';
    final groupCastId = message.metaData?.groupCastId?.trim() ?? '';
    if (message.metaData?.isBroadCastMessage == true && groupCastId.isNotEmpty) {
      return groupCastId;
    }
    return convId;
  }

  /// Submits composer text as an edit when [isEditing] is true.
  ///
  /// Returns `false` when not editing or validation fails; `true` on success.
  Future<bool> trySubmitEditFromComposer({String? text}) async {
    if (!_controller.isEditing || _controller.editingMessage == null) {
      return false;
    }
    if (text != null) {
      _controller.chatInputController.text = text;
    }
    final ok = await submitTextEditForMessage(
      _controller.editingMessage!,
      _controller.chatInputController.text.trim(),
    );
    if (ok) cancelEditMessage();
    return ok;
  }

  /// PATCHes new text for [original]. Shared by channel and thread composers.
  /// No blocking loader: the row updates in place once the edit lands.
  Future<bool> submitTextEditForMessage(
    IsmChatMessageModel original,
    String plainBody,
  ) async {
    if (plainBody.isEmpty || _controller.isMessageSent) {
      return false;
    }
    if (!original.canShowEditInFocusMenu) {
      return false;
    }
    if (plainBody == original.editableComposerText.trim()) {
      return false;
    }

    final messageId = original.messageId?.trim() ?? '';
    final conversationId = original.conversationId?.trim() ?? '';
    if (messageId.isEmpty || conversationId.isEmpty) return false;

    _controller.isMessageSent = true;
    final encrypted = IsmChatConfig.messageEncrypted ?? false;
    final encryptionId = _encryptionIdForEdit(original);
    final mediaType = _attachmentMediaTypeForEdit(original);
    final wireBodyPlain = mediaType != null
        ? IsmChatUtility.outboundAttachmentBody(
            plainBody,
            mediaType: mediaType,
          )
        : plainBody;
    final apiBody = encrypted
        ? IsmChatUtility.encryptMessage(wireBodyPlain, encryptionId)
        : wireBodyPlain;
    final tags = textEditSearchableTags(plainBody);
    final onlyEmoji = IsmChatUtility.isOnlyEmoji(plainBody);
    final nextMeta =
        _metaDataAfterTextEdit(original, plainBody, onlyEmoji: onlyEmoji);
    final metaPayload = mediaType != null
        ? _wireMetaPayloadForCaptionEdit(nextMeta, plainBody, onlyEmoji)
        : null;

    try {
      final ok = await _controller.viewModel.editMessageText(
        messageId: messageId,
        conversationId: conversationId,
        body: apiBody,
        searchableTags: tags,
        isLoading: false,
        metaData: metaPayload,
      );
      if (!ok) {
        IsmChatUtility.showToast(IsmChatStrings.editMessageFailed);
        return false;
      }

      final updated = original.copyWith(
        body: wireBodyPlain,
        searchableTags: tags,
        messageUpdated: true,
        metaData: nextMeta,
      );
      await _applyLocalMessageEdit(updated);
      return true;
    } finally {
      _controller.isMessageSent = false;
    }
  }

  /// Updates channel list, DB, conversation preview, and open thread rows.
  Future<void> _applyLocalMessageEdit(IsmChatMessageModel updated) async {
    final messageId = updated.messageId ?? '';
    final conversationId = updated.conversationId ?? '';
    if (messageId.isEmpty || conversationId.isEmpty) return;

    final key = updated.key;
    for (var i = 0; i < _controller.messages.length; i++) {
      if (_controller.messages[i].key == key ||
          _controller.messages[i].messageId == messageId) {
        _controller.messages[i] = updated;
        break;
      }
    }
    _controller.update();

    await IsmChatConfig.dbWrapper?.updateConversation(
      conversationId: conversationId,
      update: (latest) {
        if (latest == null) return null;
        final messages = Map<String, IsmChatMessageModel>.from(
          latest.messages ?? {},
        );
        for (final entry in messages.entries) {
          if (entry.value.messageId == messageId) {
            messages[entry.key] = updated;
            break;
          }
        }
        var next = latest.copyWith(messages: messages);
        if (next.lastMessageDetails?.messageId == messageId) {
          next = next.copyWith(
            lastMessageDetails: next.lastMessageDetails?.copyWith(
              body: updated.body,
              mentionedUsers: updated.mentionedUsers ?? const [],
            ),
          );
        }
        return next;
      },
    );

    IsmChatThreadController.applyMessageDetailsUpdate(updated);
    await IsmChatConfig.dbWrapper?.saveMessage(updated);
    if (IsmChatUtility.conversationControllerRegistered) {
      unawaited(
        IsmChatUtility.conversationController.getConversationsFromDB(),
      );
    }
  }

  /// Applies a remote edit (MQTT or host). Reuse from MQTT mixin.
  Future<void> applyMessageEditFromRemote(IsmChatMessageModel updated) async {
    await _applyLocalMessageEdit(updated);
  }

  IsmChatMetaData? _metaDataAfterTextEdit(
    IsmChatMessageModel original,
    String plainBody, {
    required bool onlyEmoji,
  }) {
    const captionEditableTypes = {
      IsmChatCustomMessageType.image,
      IsmChatCustomMessageType.video,
      IsmChatCustomMessageType.file,
    };
    if (captionEditableTypes.contains(original.customType)) {
      final base = original.metaData ?? IsmChatMetaData();
      return base.copyWith(
        captionMessage: plainBody,
        isOnelyEmoji: onlyEmoji,
      );
    }
    return original.metaData?.copyWith(isOnelyEmoji: onlyEmoji);
  }

  /// PATCH payload for attachment captions.
  ///
  /// [IsmChatMetaData.toMap] ends with `customMetaData`, which can still hold an
  /// old `captionMessage` and overwrite the fresh caption we just set.
  Map<String, dynamic> _wireMetaPayloadForCaptionEdit(
    IsmChatMetaData? meta,
    String plainBody,
    bool onlyEmoji,
  ) {
    final map = Map<String, dynamic>.from(meta?.toMap() ?? const {});
    map['captionMessage'] = plainBody;
    map['isOnelyEmoji'] = onlyEmoji;
    return map;
  }

  IsmChatMediaType? _attachmentMediaTypeForEdit(IsmChatMessageModel message) {
    switch (message.customType) {
      case IsmChatCustomMessageType.image:
        return message.isGifMessage
            ? IsmChatMediaType.gif
            : message.isStickerMessage
                ? IsmChatMediaType.sticker
                : IsmChatMediaType.image;
      case IsmChatCustomMessageType.video:
        return IsmChatMediaType.video;
      case IsmChatCustomMessageType.file:
        return IsmChatMediaType.file;
      default:
        return null;
    }
  }
}