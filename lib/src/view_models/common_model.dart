// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatCommonViewModel {
  IsmChatCommonViewModel(this._repository);

  final IsmChatCommonRepository _repository;

  IsmChatConversationModel? chatPendingMessages;

  Future<int?> updatePresignedUrl({
    String? presignedUrl,
    Uint8List? bytes,
    bool isLoading = false,
    IsmChatUploadBody? body,
    IsmChatUpload? upload,
  }) async {
    final respone = await _repository.updatePresignedUrl(
      presignedUrl: presignedUrl,
      bytes: bytes,
      isLoading: isLoading,
      body: body,
      upload: upload,
    );
    if (!(respone?.hasError == true)) {
      return respone?.errorCode;
    }
    return null;
  }

  Future<PresignedUrlModel?> getPresignedUrl({
    required bool isLoading,
    required String userIdentifier,
    required String mediaExtension,
    Uint8List? bytes,
    IsmChatUploadBody? body,
    IsmChatUpload? upload,
  }) async {
    final responseGetPresigned = await _repository.getPresignedUrl(
      isLoading: isLoading,
      userIdentifier: userIdentifier,
      mediaExtension: mediaExtension,
    );
    if (responseGetPresigned != null) {
      final response = await updatePresignedUrl(
        bytes: bytes,
        body: body,
        upload: upload,
        isLoading: isLoading,
        presignedUrl: responseGetPresigned.presignedUrl,
      );
      if (response == 200) {
        return responseGetPresigned;
      }
    }
    return null;
  }

  /// Presign (+ PUT) with same-name / storage-quota branching.
  Future<SameNameUploadOutcome?> postMediaUrlWithSameNameHandling({
    required String conversationId,
    required String nameWithExtension,
    required int mediaType,
    required String mediaId,
    required bool isLoading,
    Uint8List? bytes,
    IsmChatUploadBody? body,
    IsmChatUpload? upload,
    bool isUpdateThumbnail = false,
    int conversationType = 0,
  }) {
    // One source for the presign size check and the upload itself.
    final source = body ?? IsmChatUploadBody.bytes(bytes ?? Uint8List(0));
    return IsmChatSameNameAttachmentUpload.resolveAndUpload(
      fileBytes: source.length,
      isThumbnailPresign: isUpdateThumbnail,
      presign: ({required bool forceUpload}) async {
        final result = await _repository.requestMessagePresignedUrls(
          conversationId: conversationId,
          nameWithExtension: nameWithExtension,
          mediaType: mediaType,
          mediaId: mediaId,
          isLoading: isLoading,
          conversationType: conversationType,
          forceUpload: forceUpload,
        );
        if (result.response.hasError) {
          await IsmChatStorageQuotaGuard.handleResponseIfQuota(
            result.response,
          );
          return null;
        }
        final urls = result.urls;
        if (urls == null || urls.isEmpty) {
          return null;
        }
        return urls.first;
      },
      putBytes: (presignedPutUrl, _) => updatePresignedUrl(
        presignedUrl: presignedPutUrl,
        body: source,
        upload: upload,
        isLoading: isLoading,
      ),
      mediaBytes: bytes ?? Uint8List(0),
      isCancelled: () => upload?.isCancelled ?? false,
    );
  }

  Future<PresignedUrlModel?> postMediaUrl({
    required String conversationId,
    required String nameWithExtension,
    required int mediaType,
    required String mediaId,
    required bool isLoading,
    Uint8List? bytes,
    IsmChatUploadBody? body,
    IsmChatUpload? upload,
    bool isUpdateThumbnail = false,
    int conversationType = 0,
  }) async {
    final outcome = await postMediaUrlWithSameNameHandling(
      conversationId: conversationId,
      nameWithExtension: nameWithExtension,
      mediaType: mediaType,
      mediaId: mediaId,
      isLoading: isLoading,
      bytes: bytes,
      body: body,
      upload: upload,
      isUpdateThumbnail: isUpdateThumbnail,
      conversationType: conversationType,
    );
    if (outcome == null || outcome.cancelled) {
      return null;
    }
    return outcome.presigned;
  }

  Future<bool> sendMessage({
    required bool showInConversation,
    required int messageType,
    required bool encrypted,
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
    Map<String, dynamic>? events,
    List<Map<String, dynamic>>? attachments,
    List<String>? searchableTags,
    bool isBroadcast = false,
    bool isUpdateMesage = true,
  }) async {
    try {
      final response = await _repository.sendMessage(
        showInConversation: showInConversation,
        attachments: attachments,
        events: events,
        mentionedUsers: mentionedUsers,
        metaData: metaData,
        messageType: messageType,
        customType: customType,
        parentMessageId: parentMessageId,
        encrypted: encrypted,
        deviceId: deviceId,
        conversationId: conversationId,
        notificationBody: notificationBody,
        notificationTitle: notificationTitle,
        body: body,
        searchableTags: searchableTags,
      );
      if (response == null) return false;
      if (!isUpdateMesage) return false;
      if (isBroadcast) {
        final chatPageController = IsmChatUtility.chatPageController;
        // If server rejected the message, mark it invalid so UI shows error icon.
        if (response.respone.hasError == true) {
          for (var x = 0; x < chatPageController.messages.length; x++) {
            final msg = chatPageController.messages[x];
            if (msg.sentAt != createdAt || msg.messageId?.isNotEmpty == true) {
              continue;
            }
            msg
              ..messageId = ''
              ..isInvalidMessage = true
              ..isUploading = false;
            chatPageController.messages[x] = msg;
            break;
          }
          return false;
        }
        for (var x = 0; x < chatPageController.messages.length; x++) {
          var messages = chatPageController.messages[x];
          if (messages.messageId?.isNotEmpty == true ||
              messages.sentAt != createdAt) {
            continue;
          }
          messages
            ..messageId = response.messageId
            ..deliveredToAll = false
            ..readByAll = false
            ..isUploading = false;
          chatPageController.messages[x] = messages;
        }
      } else {
        final dbBox = IsmChatConfig.dbWrapper;
        final chatPendingMessagesData = await dbBox
            ?.getConversation(conversationId, dbBox: IsmChatDbBox.pending);
        if (chatPendingMessagesData != null) {
          chatPendingMessages = chatPendingMessagesData;
        }
        final pendingMessage = chatPendingMessages?.messages?['$createdAt'];
        if (pendingMessage != null &&
            [200, 403].contains(response.respone.errorCode)) {
          if (response.messageId.isNotEmpty) {
            pendingMessage
              ..messageId = response.messageId
              ..deliveredToAll = false
              ..readByAll = false
              ..isUploading = false;

            // Update attachments with server URLs (from ismPostMediaUrl)
            // This replaces local file paths with server URLs after media upload
            if (attachments != null && attachments.isNotEmpty) {
              final updatedAttachments =
                  attachments.map(AttachmentModel.fromMap).toList();
              pendingMessage.attachments = updatedAttachments;
            }
          } else if (response.respone.errorCode == 403) {
            final quotaHandled =
                await IsmChatStorageQuotaGuard.handleResponseIfQuota(
              response.respone,
            );
            if (quotaHandled) {
              // Storage quota — keep pending draft for retry (same-name handoff).
              pendingMessage
                ..messageId = ''
                ..isInvalidMessage = false
                ..isUploading = true;
              await _updatePendingRow(
                conversationId,
                createdAt,
                row: pendingMessage,
              );
              return false;
            }
            pendingMessage
              ..messageId = ''
              ..isInvalidMessage = true;
            // Profanity (`errorCode` 3): only surface the API error text.
            if (response.respone.isProfanityBlocked) {
              unawaited(
                IsmChatUtility.showErrorDialog(
                  response.respone.apiErrorMessage(
                    fallback: 'Message not sent',
                  ),
                ),
              );
            }
          }
          // Slack-style threads: a reply that lives only in a thread is stored
          // like any message (so it survives a restart and the panel can show
          // it), but it must not become the conversation's preview — the
          // channel timeline filters it out either way.
          final isThreadOnlyReply =
              IsmChatThreadCoordinator.isThreadOnlyReply(pendingMessage);
          // Main first, then pending: a chat reload (MQTT receipt, incoming
          // message) that runs between the two writes must still find the
          // row in one of the boxes, or the sent bubble vanishes until the
          // next sync. Both go through the per-conversation write queue so a
          // concurrent receipt/insert cannot overwrite this row either.
          final conversationModel = await _saveAndShowRow(
            conversationId,
            (latest) {
              if (latest == null) return null;
              final messages = Map<String, IsmChatMessageModel>.from(
                latest.messages ?? const {},
              )..['$createdAt'] = pendingMessage;
              return latest.copyWith(
                lastMessageDetails: _previewAfterSend(
                  latest.lastMessageDetails,
                  pendingMessage,
                ),
                messages: messages,
              );
            },
          );
          // An emptied pending set needs no separate delete: it reads as
          // nothing pending in both stores.
          await dbBox?.updateConversation(
            conversationId: conversationId,
            dbBox: IsmChatDbBox.pending,
            update: (latest) {
              final pending = latest?.messages;
              if (latest == null ||
                  pending == null ||
                  !pending.containsKey('$createdAt')) {
                return null;
              }
              return latest.copyWith(
                messages: Map<String, IsmChatMessageModel>.from(pending)
                  ..remove('$createdAt'),
              );
            },
          );
          chatPendingMessages?.messages?.remove('$createdAt');
          // Hand the server id to the open thread panel so its optimistic row
          // becomes a real message and the root badge moves once.
          if (isThreadOnlyReply && response.messageId.isNotEmpty) {
            IsmChatThreadController.instance?.confirmLocalReply(
              sentAt: createdAt,
              messageId: response.messageId,
            );
          }
          if (response.messageId.isNotEmpty) {
            unawaited(
              IsmChatSelfChatStatusCoordinator.acknowledgeAfterSend(
                conversationId: conversationId,
                messageId: response.messageId,
                conversation: conversationModel,
              ),
            );
          }
          return true;
        }
        // Server rejected message -> mark it failed so UI shows error icon
        // instead of clock forever, and stop retrying automatically.
        if (pendingMessage != null && response.respone.hasError == true) {
          final quotaHandled =
              await IsmChatStorageQuotaGuard.handleResponseIfQuota(
            response.respone,
          );
          if (quotaHandled) {
            pendingMessage
              ..messageId = ''
              ..isInvalidMessage = false
              ..isUploading = true;
            await _updatePendingRow(
              conversationId,
              createdAt,
              row: pendingMessage,
            );
            return false;
          }

          pendingMessage
            ..messageId = ''
            ..isInvalidMessage = true
            ..isUploading = false;
          // Same failure UI inside the thread panel.
          if (IsmChatThreadCoordinator.isThreadOnlyReply(pendingMessage)) {
            IsmChatThreadController.instance?.mutateLocalReply(
              createdAt,
              (row) {
                row
                  ..messageId = ''
                  ..isInvalidMessage = true
                  ..isUploading = false;
                return true;
              },
              onlyUnsent: true,
            );
          }

          chatPendingMessages?.messages
              ?.removeWhere((key, value) => key == '$createdAt');
          // Remove only this row from the latest pending copy: saving the
          // snapshot read before the API call dropped messages queued since.
          await _updatePendingRow(conversationId, createdAt);

          // Persist the failed message into main conversation so the user sees it.
          await _saveAndShowRow(
            conversationId,
            (stored) {
              if (stored == null) return null;
              final next = stored.copyWith(
                messages: Map<String, IsmChatMessageModel>.from(
                  stored.messages ?? const {},
                )..['$createdAt'] = pendingMessage,
              );
              final preview = stored.lastMessageDetails;
              if (!_mayChangePreview(preview, pendingMessage)) return next;
              return next.copyWith(
                lastMessageDetails: preview?.copyWith(
                  reactionType: '',
                  messageId: '',
                  action: '',
                  customType: pendingMessage.customType,
                  body: pendingMessage.body,
                  mentionedUsers: pendingMessage.mentionedUsers ?? const [],
                  sentAt: pendingMessage.sentAt,
                  isInvalidMessage: true,
                ),
                lastMessageSentAt: pendingMessage.sentAt,
              );
            },
          );

          // Show the API error text (not a static "Message not sent").
          // [IsmChatResponseModel.apiErrorMessage] also covers nested keys.
          final message = response.respone.apiErrorMessage(
            fallback: [413, 422].contains(response.respone.errorCode)
                ? 'Message is too long to send.'
                : 'Message not sent',
          );
          unawaited(IsmChatUtility.showErrorDialog(message));

          return false;
        }
      }
      return false;
    } catch (e, st) {
      IsmChatLog.error(e, st);
      return false;
    }
  }

  Future<(bool, IsmChatResponseModel?)> sendPaidWalletMessage({
    required bool showInConversation,
    required int messageType,
    required bool encrypted,
    required String deviceId,
    required String conversationId,
    required String body,
    required String notificationBody,
    required String notificationTitle,
    required int createdAt,
    required String customType,
    String? parentMessageId,
    Map<String, dynamic>? metaData,
    List<Map<String, dynamic>>? mentionedUsers,
    Map<String, dynamic>? events,
    List<Map<String, dynamic>>? attachments,
  }) async {
    try {
      final response = await _repository.sendPaidWalletMessage(
        showInConversation: showInConversation,
        messageType: messageType,
        encrypted: encrypted,
        deviceId: deviceId,
        conversationId: conversationId,
        body: body,
        notificationBody: notificationBody,
        notificationTitle: notificationTitle,
        attachments: attachments,
        customType: customType,
        events: events,
        mentionedUsers: mentionedUsers,
        parentMessageId: parentMessageId,
        metaData: metaData,
      );
      if (response == null) return (false, response?.$2);
      final dbBox = IsmChatConfig.dbWrapper;
      final chatPendingMessagesData = await dbBox
          ?.getConversation(conversationId, dbBox: IsmChatDbBox.pending);
      if (chatPendingMessagesData != null) {
        chatPendingMessages = chatPendingMessagesData;
      }

      final pendingMessage = chatPendingMessages?.messages?['$createdAt'];
      if (pendingMessage != null) {
        pendingMessage
          ..messageId = response.$1
          ..deliveredToAll = false
          ..readByAll = false
          ..isUploading = false;
        chatPendingMessages?.messages
            ?.removeWhere((key, value) => key == '$createdAt');
        // Main first, then pending, both in the write queue (same order as
        // sendMessage) so a reload in between still finds the row.
        await _saveAndShowRow(
          conversationId,
          (conversationModel) => conversationModel?.copyWith(
            lastMessageDetails: _previewAfterSend(
              conversationModel.lastMessageDetails,
              pendingMessage,
            ),
            messages: Map<String, IsmChatMessageModel>.from(
              conversationModel.messages ?? const {},
            )..['$createdAt'] = pendingMessage,
          ),
        );
        await _updatePendingRow(conversationId, createdAt);
      }
      return (true, response.$2);
    } catch (e, st) {
      IsmChatLog.error(e, st);
      return (false, null);
    }
  }

  /// Saves a conversation and, when the SDK chat list is in use, its row.
  Future<IsmChatConversationModel?> _saveAndShowRow(
    String conversationId,
    IsmChatConversationModel? Function(IsmChatConversationModel? stored) save,
  ) async =>
      IsmChatUtility.conversationControllerRegistered
          ? IsmChatUtility.conversationController.updateConversationRow(
              conversationId: conversationId,
              save: save,
            )
          : IsmChatConfig.dbWrapper?.updateConversation(
              conversationId: conversationId,
              update: save,
            );

  /// Whether the result of sending [message] may change [preview].
  ///
  /// A newer preview stays as it is: giving it this message's id made the next
  /// list reload bring this older message back. A reply that lives only in its
  /// thread is never the preview.
  bool _mayChangePreview(
    LastMessageDetails? preview,
    IsmChatMessageModel message,
  ) =>
      !IsmChatThreadCoordinator.isThreadOnlyReply(message) &&
      (preview?.sentAt ?? 0) <= message.sentAt;

  /// [preview] after the server answered the send of [message].
  LastMessageDetails? _previewAfterSend(
    LastMessageDetails? preview,
    IsmChatMessageModel message,
  ) =>
      _mayChangePreview(preview, message)
          ? preview?.copyWith(
              reactionType: '',
              messageId: message.messageId,
              action: '',
              isInvalidMessage: message.isInvalidMessage ?? false,
            )
          : preview;

  /// Replaces ([row]) or removes (no [row]) the pending row keyed by
  /// [createdAt] on the latest stored pending copy, inside the write queue.
  Future<void> _updatePendingRow(
    String conversationId,
    int createdAt, {
    IsmChatMessageModel? row,
  }) async {
    await IsmChatConfig.dbWrapper?.updateConversation(
      conversationId: conversationId,
      dbBox: IsmChatDbBox.pending,
      update: (latest) {
        final pending = latest?.messages;
        if (latest == null ||
            pending == null ||
            !pending.containsKey('$createdAt')) {
          return null;
        }
        final next = Map<String, IsmChatMessageModel>.from(pending);
        if (row == null) {
          next.remove('$createdAt');
        } else {
          next['$createdAt'] = row;
        }
        return latest.copyWith(messages: next);
      },
    );
  }

  List<IsmChatMessageModel> sortMessages(List<IsmChatMessageModel> messages) {
    // Date rows are UI-only; strip any persisted/in-memory copies before
    // re-inserting so unblock/reload flows do not show duplicate date stamps.
    final withoutDateStamps = messages
        .where((m) => m.customType != IsmChatCustomMessageType.date)
        .toList()
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));

    return _parseMessagesWithDate(withoutDateStamps);
  }

  List<IsmChatMessageModel> _parseMessagesWithDate(
    List<IsmChatMessageModel> messages,
  ) {
    if (messages.isEmpty) {
      return [];
    }

    final dayGroups = <List<IsmChatMessageModel>>[];
    var currentGroup = <IsmChatMessageModel>[messages.first];

    for (var index = 1; index < messages.length; index++) {
      final previous = messages[index - 1];
      final current = messages[index];
      final sameDay = DateTime.fromMillisecondsSinceEpoch(previous.sentAt)
          .isSameDay(DateTime.fromMillisecondsSinceEpoch(current.sentAt));
      if (sameDay) {
        currentGroup.add(current);
      } else {
        dayGroups.add(currentGroup);
        currentGroup = [current];
      }
    }
    dayGroups.add(currentGroup);

    final allMessages = <IsmChatMessageModel>[];
    for (final group in dayGroups) {
      allMessages
        ..add(IsmChatMessageModel.fromDate(group.first.sentAt))
        ..addAll(group);
    }
    return allMessages;
  }

  Future<IsmChatResponseModel?> createConversation({
    required bool typingEvents,
    required bool readEvents,
    required bool pushNotifications,
    required List<String> members,
    required bool isGroup,
    required int conversationType,
    List<String>? searchableTags,
    Map<String, dynamic>? metaData,
    String? conversationTitle,
    String? conversationImageUrl,
    String? customType,
    bool selfChat = false,
    bool isLoading = false,
  }) async =>
      await _repository.createConversation(
        typingEvents: typingEvents,
        readEvents: readEvents,
        pushNotifications: pushNotifications,
        members: members,
        isGroup: isGroup,
        metaData: metaData,
        conversationType: conversationType,
        conversationImageUrl: conversationImageUrl,
        conversationTitle: conversationTitle,
        isLoading: isLoading,
        customType: customType,
        searchableTags: searchableTags,
        selfChat: selfChat,
      );

  Future<List<IsmChatMessageModel>> getChatMessages({
    required String conversationId,
    int? lastMessageTimestamp,
    int limit = 20,
    int skip = 0,
    String? searchText,
    bool isLoading = false,
  }) async {
    var messages = await _repository.getChatMessages(
      conversationId: conversationId,
      lastMessageTimestamp: lastMessageTimestamp,
      limit: limit,
      skip: skip,
      searchText: searchText,
      isLoading: isLoading,
    );

    if (messages == null) {
      return [];
    }
    messages.removeWhere((e) => [
          IsmChatActionEvents.clearConversation.name,
          IsmChatActionEvents.deleteConversationLocally.name,
          IsmChatActionEvents.reactionAdd.name,
          IsmChatActionEvents.reactionRemove.name,
          IsmChatActionEvents.conversationDetailsUpdated.name,
        ].contains(e.action));
    messages.removeWhere(IsmChatConversationPinCoordinator.isStatusMessage);
    messages = sortMessages(messages);
    return messages;
  }
}
