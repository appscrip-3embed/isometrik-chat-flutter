// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'dart:async';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// View model for the chat page controller.
///
/// This view model provides business logic and coordinates between the
/// controller and repository layers. It handles data transformation and
/// business rules for message operations.
///
/// **Responsibilities:**
/// - Message retrieval and processing
/// - Message filtering (removes action messages)
/// - Message deduplication
/// - Database integration
/// - Business logic for message operations
///
/// **Architecture:**
/// - Part of MVVM pattern (Model-View-ViewModel)
/// - Coordinates between Controller and Repository
/// - Handles data transformation
///
/// **Usage:**
/// ```dart
/// final viewModel = IsmChatPageViewModel(repository);
/// final messages = await viewModel.getChatMessages(
///   conversationId: 'conv123',
///   lastMessageTimestamp: 0,
/// );
/// ```
///
/// **See Also:**
/// - [IsmChatPageController] - Controller that uses this view model
/// - [IsmChatPageRepository] - Repository for data access
/// - [ARCHITECTURE.md] - Architecture documentation
class IsmChatPageViewModel {
  /// Creates a new instance of [IsmChatPageViewModel].
  ///
  /// **Parameters:**
  /// - `_repository`: The repository instance for data access.
  IsmChatPageViewModel(this._repository);

  /// The repository instance for message operations.
  ///
  /// This repository provides access to the API and database for retrieving
  /// and managing messages.
  final IsmChatPageRepository _repository;

  /// Loads channel messages.
  ///
  /// **Threads:** when [IsmChatConfig.threadsEnabled] is on, the request adds
  /// `feedType=main` ([IsmChatThreadCoordinator.timelineFeedType]) so the
  /// server leaves thread-only replies out, and any that still arrive (legacy
  /// rows, "also sent to channel" edge cases) are filtered before they reach
  /// the local database. With threads off nothing changes: no query param, no
  /// filtering.
  Future<List<IsmChatMessageModel>> getChatMessages({
    required String conversationId,
    int? lastMessageTimestamp,
    int limit = 20,
    int skip = 0,
    String? searchText,
    bool isLoading = false,
    bool isBroadcast = false,
    IsmChatFeedType? feedType,
    bool showStatusEvents = false,
  }) async =>
      (await getChatMessagesPage(
        conversationId: conversationId,
        lastMessageTimestamp: lastMessageTimestamp,
        limit: limit,
        skip: skip,
        searchText: searchText,
        isLoading: isLoading,
        isBroadcast: isBroadcast,
        feedType: feedType,
        showStatusEvents: showStatusEvents,
      ))
          .messages;

  /// Same as [getChatMessages], plus `rawCount`: rows the server returned
  /// before client-side filtering (`null` when the request failed).
  ///
  /// Paging must advance `skip` by `rawCount`, not by visible rows — reactions,
  /// banners and merged call events are dropped here but still occupy server
  /// offsets.
  Future<({List<IsmChatMessageModel> messages, int? rawCount})>
      getChatMessagesPage({
    required String conversationId,
    int? lastMessageTimestamp,
    int limit = 20,
    int skip = 0,
    String? searchText,
    bool isLoading = false,
    bool isBroadcast = false,
    IsmChatFeedType? feedType,
    bool showStatusEvents = false,
  }) async {
    var messages = await _repository.getChatMessages(
      conversationId: conversationId,
      lastMessageTimestamp: lastMessageTimestamp,
      limit: limit,
      skip: skip,
      searchText: searchText,
      isLoading: isLoading,
      feedType: feedType ?? IsmChatThreadCoordinator.timelineFeedType,
      showStatusEvents: showStatusEvents,
    );

    if (messages == null) {
      return (messages: <IsmChatMessageModel>[], rawCount: null);
    }
    final rawCount = messages.length;
    // Keep thread-only replies out of the channel list and the local DB.
    messages.removeWhere(IsmChatThreadCoordinator.shouldHideFromTimeline);
    messages.removeWhere((e) => [
          IsmChatActionEvents.clearConversation.name,
          IsmChatActionEvents.deleteConversationLocally.name,
          IsmChatActionEvents.reactionAdd.name,
          IsmChatActionEvents.reactionRemove.name,
          IsmChatActionEvents.conversationDetailsUpdated.name,
          IsmChatActionEvents.messageDetailsUpdated.name,
        ].contains(e.action));
    messages.removeWhere(IsmChatConversationPinCoordinator.isStatusMessage);
    // Block/unblock banners are managed locally (Option A), not merged from API.
    messages.removeWhere(IsmChatBlockUnblockCoordinator.isBannerMessage);
    var conversation =
        await IsmChatConfig.dbWrapper?.getConversation(conversationId);
    messages.removeWhere((m) => !m.isVisibleInGroupChat(conversation));
    if (searchText == null || searchText.isEmpty) {
      // The chat may have closed while the request was in flight.
      final controller = IsmChatUtility.chatPageControllerRegistered
          ? IsmChatUtility.chatPageController
          : null;
      if (controller != null && controller.messages.isNotEmpty) {
        messages.removeWhere(
            (e) => e.messageId == controller.messages.last.messageId);
      }

      if (!isBroadcast) {
        final fetched = messages;
        // Queued write so MQTT inserts/receipts landing meanwhile are kept.
        // When this user has no stored row yet (newly added member, rejoined
        // after exit-and-delete, not yet synced into the list), seed it from
        // the open chat; otherwise API messages were dropped and the chat
        // stayed empty for that user.
        await IsmChatConfig.dbWrapper?.updateConversation(
          conversationId: conversationId,
          update: (latest) {
            final openConversation = controller?.conversation;
            final base = latest ??
                (openConversation?.conversationId == conversationId
                    ? openConversation
                    : null);
            if (base == null) return null;
            var messageMap = Map<String, IsmChatMessageModel>.from(
              latest?.messages ?? {},
            );
            for (final message in fetched) {
              messageMap = IsmChatDBWrapper.mergeCallMessageIntoMap(
                messageMap,
                message,
              );
            }
            return base.copyWith(messages: messageMap);
          },
        );
      } else {
        messages = messages;
      }
    } else {
      messages = messages;
    }

    return (messages: messages, rawCount: rawCount);
  }

  Future<List<IsmChatMessageModel>> getBroadcastMessages({
    required String groupcastId,
    int? lastMessageTimestamp,
    int limit = 20,
    int skip = 0,
    int sort = -1,
    bool isLoading = false,
    List<String>? ids,
    String? searchText,
    String? messageTypes,
    String? customTypes,
    String? attachmentTypes,
    String? showInConversation,
    String? parentMessageId,
    bool isBroadcast = false,
  }) async {
    var messages = await _repository.getBroadcastMessages(
      groupcastId: groupcastId,
      hideNewConversationsForSender: false,
      sendPushForNewConversationCreated: true,
      notifyOnCompletion: true,
      executionFinished: false,
      attachmentTypes: attachmentTypes,
      customTypes: customTypes,
      ids: ids,
      isLoading: isLoading,
      lastMessageTimestamp: lastMessageTimestamp,
      limit: limit,
      messageTypes: messageTypes,
      parentMessageId: parentMessageId,
      searchText: searchText,
      showInConversation: showInConversation,
      skip: skip,
      sort: sort,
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
    if (searchText == null || searchText.isEmpty) {
      // The chat may have closed while the request was in flight.
      final controller = IsmChatUtility.chatPageControllerRegistered
          ? IsmChatUtility.chatPageController
          : null;
      if (controller != null && controller.messages.isNotEmpty) {
        messages.removeWhere(
            (e) => e.messageId == controller.messages.last.messageId);
      }
      messages = messages;
    } else {
      messages = messages;
    }
    return messages;
  }

  Future<void> readMessage({
    required String conversationId,
    required String messageId,
  }) async =>
      await _repository.readMessage(
        conversationId: conversationId,
        messageId: messageId,
      );

  Future<void> notifyTyping({required String conversationId}) async =>
      await _repository.notifyTyping(
        conversationId: conversationId,
      );

  Future<ModelWrapper> getConverstaionDetails(
          {required String conversationId,
          String? ids,
          bool? includeMembers,
          int? membersSkip,
          int? membersLimit,
          bool? isLoading}) async =>
      await _repository.getConverstaionDetails(
          conversationId: conversationId,
          includeMembers: includeMembers,
          isLoading: isLoading);

  Future<bool> blockUser(
      {required String opponentId,
      required String conversationId,
      bool isLoading = false}) async {
    final response = await _repository.blockUser(
        opponentId: opponentId, isLoading: isLoading);

    if (response?.hasError ?? true) {
      return false;
    }

    return true;
  }

  /// Add members to a conversation
  Future<IsmChatResponseModel?> addMembers(
          {required List<String> memberList,
          required String conversationId,
          bool isLoading = false}) async =>
      await _repository.addMembers(
          memberList: memberList,
          conversationId: conversationId,
          isLoading: isLoading);

  /// See [IsmChatPageRepository.changeGroupType].
  Future<IsmChatResponseModel?> changeGroupType({
    required String conversationId,
    required IsmChatConversationType type,
  }) =>
      _repository.changeGroupType(conversationId: conversationId, type: type);

  /// change group title
  Future<IsmChatResponseModel?> changeGroupTitle({
    required String conversationTitle,
    required String conversationId,
    required bool isLoading,
  }) async =>
      await _repository.changeGroupTitle(
        conversationTitle: conversationTitle,
        conversationId: conversationId,
        isLoading: isLoading,
      );

  /// change group title
  Future<IsmChatResponseModel?> changeGroupProfile({
    required String conversationImageUrl,
    required String conversationId,
    required bool isLoading,
  }) async =>
      await _repository.changeGroupProfile(
          conversationImageUrl: conversationImageUrl,
          conversationId: conversationId,
          isLoading: isLoading);

  /// Remove members from conversation
  Future<IsmChatResponseModel?> removeMember({
    required String conversationId,
    required String userId,
    bool isLoading = false,
  }) async =>
      await _repository.removeMembers(conversationId, userId, isLoading);

  /// Get eligible members to add to a conversation
  Future<List<UserDetails>?> getEligibleMembers({
    required String conversationId,
    bool isLoading = false,
    int limit = 20,
    int skip = 0,
    String? searchTag,
  }) async =>
      await _repository.getEligibleMembers(
        conversationId: conversationId,
        isLoading: isLoading,
        limit: limit,
        skip: skip,
        searchTag: searchTag,
      );

  /// One page of group members. See
  /// [IsmChatPageRepository.getConversationMembers].
  Future<List<UserDetails>?> getConversationMembers({
    required String conversationId,
    int skip = 0,
    String? searchTag,
  }) =>
      _repository.getConversationMembers(
        conversationId: conversationId,
        skip: skip,
        searchTag: searchTag,
      );

  /// Leave conversation
  Future<IsmChatResponseModel?> leaveConversation(
    String conversationId,
    bool isLoading, {
    IsmChatLeaveGroupMode mode = IsmChatLeaveGroupMode.deleteForMe,
  }) async =>
      await _repository.leaveConversation(conversationId, isLoading,
          mode: mode);

  /// make admin api
  Future<IsmChatResponseModel?> makeAdmin({
    required String memberId,
    required String conversationId,
    bool isLoading = false,
  }) async =>
      await _repository.makeAdmin(memberId, conversationId, isLoading);

  /// Remove member as admin from conversation
  Future<IsmChatResponseModel?> removeAdmin({
    required String conversationId,
    required String memberId,
    bool isLoading = false,
  }) async =>
      await _repository.removeAdmin(conversationId, memberId, isLoading);

  Future<List<UserDetails>?> getMessageDeliverTime({
    required String conversationId,
    required String messageId,
  }) async =>
      await _repository.getMessageDeliverTime(
        conversationId: conversationId,
        messageId: messageId,
      );

  Future<List<UserDetails>?> getMessageReadTime({
    required String conversationId,
    required String messageId,
  }) async =>
      await _repository.getMessageReadTime(
        conversationId: conversationId,
        messageId: messageId,
      );

  Future<bool> deleteMessageForMe(
    IsmChatMessages messages, {
    bool isRetryAttempt = false,
  }) async {
    final conversationId = messages.values.first.conversationId ?? '';
    messages.removeWhere((key, value) => value.messageId == '');
    if (messages.isEmpty) {
      return true;
    }
    final myMessages = messages.entries
        .where((m) =>
            m.value.sentByMe &&
            m.value.customType != IsmChatCustomMessageType.deletedForEveryone)
        .toList();
    if (myMessages.isNotEmpty) {
      var response = await _repository.deleteMessageForMe(
        conversationId: conversationId,
        messageIds: myMessages.map((e) => e.value.messageId).join(','),
      );
      if (response == null || response.hasError) {
        await _presentDeleteFailure(
          operationTitle: IsmChatStrings.deleteForMeFailed,
          response: response,
          isRetryAttempt: isRetryAttempt,
          onRetry: () => deleteMessageForMe(messages, isRetryAttempt: true),
        );
        return false;
      }
      // Media-storage quota: when quota is on the delete frees bytes; keep the
      // cached usage in sync (no-op when quota is off / no figures returned).
      IsmChatStorageQuotaGuard.syncUsageFromResponse(response);
    }

    // Server-backed rows match by messageId; unsent ones (empty id) by their
    // key, so deleting one failed message no longer removes all of them.
    final deletedIds = {
      for (final x in messages.values)
        if ((x.messageId ?? '').isNotEmpty) x.messageId,
    };
    final deletedKeys = {
      for (final x in messages.entries)
        if ((x.value.messageId ?? '').isEmpty) x.key,
    };
    final saved = await IsmChatConfig.dbWrapper?.updateConversation(
      conversationId: conversationId,
      update: (conversation) {
        final allMessages = conversation?.messages;
        if (conversation == null || allMessages == null) return null;
        return conversation.copyWith(
          messages: Map<String, IsmChatMessageModel>.from(allMessages)
            ..removeWhere(
              (key, value) => (value.messageId ?? '').isNotEmpty
                  ? deletedIds.contains(value.messageId)
                  : deletedKeys.contains(key),
            ),
        );
      },
    );
    if (saved == null) {
      return false;
    }

    if (IsmChatUtility.chatPageControllerRegistered) {
      await IsmChatUtility.chatPageController.getMessagesFromDB(conversationId);
    }
    return true;
  }

  Future<bool> deleteMessageForEveryone(
    IsmChatMessages messages, {
    bool isRetryAttempt = false,
  }) async {
    final eligible = IsmChatMessages.from(messages)
      ..removeWhere((key, value) => !value.isEligibleForDeleteForEveryone);
    if (eligible.isEmpty) {
      return true;
    }

    final conversationId = _conversationIdForDelete(eligible);
    if (conversationId.isEmpty) {
      return false;
    }

    final messageIds = eligible.values
        .map((e) => (e.messageId ?? '').trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    if (messageIds.isEmpty) {
      return false;
    }

    // Delete each message ID individually for compatibility with servers
    // that only honor the first ID from a comma-separated query param.
    final deletedIds = <String>[];
    IsmChatResponseModel? lastFailure;
    var sawRetryableFailure = false;
    for (final messageId in messageIds) {
      final response = await _repository.deleteMessageForEveryone(
        conversationId: conversationId,
        messages: messageId,
      );
      if (response == null || response.hasError) {
        // Slack-style threads: the server refuses to delete a root that still
        // has replies (errorCode 4). Tell the user instead of failing silently.
        if (IsmChatThreadCoordinator.isRootDeleteBlocked(response)) {
          IsmChatUtility.showToast(IsmChatStrings.threadRootDeleteBlocked);
        } else {
          sawRetryableFailure = true;
          lastFailure = response;
        }
        continue;
      }
      deletedIds.add(messageId);
      // Media-storage quota: sync freed bytes into cached usage when quota is on.
      IsmChatStorageQuotaGuard.syncUsageFromResponse(response);
      // A deleted thread reply lowers its root's badge; keep the open panel and
      // the cached root in step (no-op with threads off).
      final deleted = eligible.values.cast<IsmChatMessageModel?>().firstWhere(
            (e) => (e?.messageId ?? '') == messageId,
            orElse: () => null,
          );
      if (deleted != null && IsmChatThreadCoordinator.isThreadReply(deleted)) {
        IsmChatThreadController.instance?.applyReplyDeleted(messageId);
        await _decrementCachedRootReplyCount(
          conversationId: conversationId,
          threadRootId: deleted.threadRootId ?? '',
        );
      }
    }

    if (deletedIds.isEmpty) {
      if (sawRetryableFailure) {
        await _presentDeleteFailure(
          operationTitle: IsmChatStrings.deleteForEveryoneFailed,
          response: lastFailure,
          isRetryAttempt: isRetryAttempt,
          onRetry: () => deleteMessageForEveryone(
            messages,
            isRetryAttempt: true,
          ),
        );
      }
      return false;
    }

    final saved = await IsmChatConfig.dbWrapper?.updateConversation(
      conversationId: conversationId,
      update: (conversation) {
        final allMessages = conversation?.messages;
        if (conversation == null || allMessages == null) return null;
        final next = Map<String, IsmChatMessageModel>.from(allMessages);
        for (final entry in allMessages.entries) {
          final messageId = (entry.value.messageId ?? '').trim();
          if (messageId.isEmpty || !deletedIds.contains(messageId)) continue;
          next[entry.key] = entry.value.copyWith(
            customType: IsmChatCustomMessageType.deletedForEveryone,
            reactions: [],
          );
        }
        return conversation.copyWith(messages: next);
      },
    );
    if (saved == null) {
      return false;
    }
    if (IsmChatUtility.chatPageControllerRegistered) {
      await IsmChatUtility.chatPageController.getMessagesFromDB(conversationId);
    }

    final allSucceeded = deletedIds.length == messageIds.length;
    if (!allSucceeded && sawRetryableFailure) {
      final retryMap = _deleteMessagesExcludingIds(messages, deletedIds);
      await _presentDeleteFailure(
        operationTitle: IsmChatStrings.deleteForEveryoneFailed,
        response: lastFailure,
        isRetryAttempt: isRetryAttempt,
        onRetry: () => deleteMessageForEveryone(
          retryMap,
          isRetryAttempt: true,
        ),
      );
    }
    return allSucceeded;
  }

  /// Host [IsmChatConfig.chatInvalidate]: use [IsmChatResponseModel.userFacingApiErrorMessage]
  /// for delete URLs, or skip dialog when the SDK already shows this flow.
  Future<void> _presentDeleteFailure({
    required String operationTitle,
    required IsmChatResponseModel? response,
    required bool isRetryAttempt,
    required Future<bool> Function() onRetry,
  }) async {
    if (isRetryAttempt) {
      final detail = response?.userFacingApiErrorMessage(
            fallback: IsmChatStrings.deleteRetryFailed,
          ) ??
          IsmChatStrings.deleteRetryFailed;
      await IsmChatUtility.showErrorDialog(
        detail,
        title: operationTitle,
      );
      return;
    }
    final detail = response?.userFacingApiErrorMessage(
          fallback: operationTitle,
        ) ??
        operationTitle;
    await IsmChatUtility.showErrorDialog(
      detail,
      title: operationTitle,
      onRetry: () {
        unawaited(onRetry());
      },
    );
  }

  IsmChatMessages _deleteMessagesExcludingIds(
    IsmChatMessages source,
    List<String> excludeMessageIds,
  ) {
    if (excludeMessageIds.isEmpty) {
      return IsmChatMessages.from(source);
    }
    final exclude = excludeMessageIds.map((e) => e.trim()).toSet();
    return IsmChatMessages.from(source)
      ..removeWhere(
        (key, value) => exclude.contains((value.messageId ?? '').trim()),
      );
  }

  String _conversationIdForDelete(IsmChatMessages messages) {
    for (final message in messages.values) {
      final id = (message.conversationId ?? '').trim();
      if (id.isNotEmpty) {
        return id;
      }
    }
    if (IsmChatUtility.chatPageControllerRegistered) {
      return (IsmChatUtility.chatPageController.conversation?.conversationId ??
              '')
          .trim();
    }
    return '';
  }

  /// Lowers the cached root's `replyCount` after one of its replies was
  /// deleted, so the "N replies" footer does not over-count until the next
  /// fetch. No-op when threads are off or the root is not cached.
  Future<void> _decrementCachedRootReplyCount({
    required String conversationId,
    required String threadRootId,
  }) async {
    if (!IsmChatThreadCoordinator.isEnabled) return;
    if (conversationId.isEmpty || threadRootId.isEmpty) return;
    await IsmChatConfig.dbWrapper?.updateConversation(
      conversationId: conversationId,
      update: (latest) {
        if (latest == null) return null;
        final messages = Map<String, IsmChatMessageModel>.from(
          latest.messages ?? {},
        );
        for (final entry in messages.entries.toList()) {
          if ((entry.value.messageId ?? '') != threadRootId) continue;
          messages[entry.key] =
              IsmChatThreadCoordinator.applyReplyRemovalToRoot(entry.value);
          return latest.copyWith(messages: messages);
        }
        return null;
      },
    );
  }

  Future<bool> clearAllMessages({
    required String conversationId,
    bool fromServer = true,
  }) async {
    if (fromServer) {
      final response = await _repository.clearAllMessages(
        conversationId: conversationId,
      );
      if (response?.hasError != false) {
        return false;
      }
    }
    await IsmChatConfig.dbWrapper
        ?.clearAllMessage(conversationId: conversationId);
    await IsmChatUtility.conversationController.getChatConversations();
    return true;
  }

  Future<void> readAllMessages({
    required String conversationId,
    required int timestamp,
  }) async =>
      await _repository.readAllMessages(
        conversationId: conversationId,
        timestamp: timestamp,
      );

  Future<List<IsmChatPrediction>?> getLocation({
    required String latitude,
    required String longitude,
    required String searchKeyword,
  }) async =>
      await _repository.getLocation(
        latitude: latitude,
        longitude: longitude,
        query: searchKeyword,
      );

  Map<String, int> generateIndexedMessageList(
      List<IsmChatMessageModel> messages) {
    final indexedMap = <String, int>{};
    for (var i = 0; i < messages.length; i++) {
      final x = messages[messages.length - 1 - i];
      if ([
        IsmChatCustomMessageType.date,
        IsmChatCustomMessageType.block,
        IsmChatCustomMessageType.unblock,
        IsmChatCustomMessageType.conversationCreated,
      ].contains(x.customType)) {
        continue;
      }
      final id = x.messageId;
      if (id == null || id.isEmpty) {
        continue;
      }
      indexedMap[id] = i;
    }
    return indexedMap;
  }

  /// Returns [messages] with exactly one `conversationCreated` row (the
  /// end-to-end / "created a group" notice), placed above every other row.
  ///
  /// The server stores its own `conversationCreated` row, and its `sentAt`
  /// can be later than the chat's first message. Only checking the first row
  /// then added a local placeholder above that message while the server row
  /// still showed below it, so the notice appeared twice. The earliest
  /// stored row is kept, since it holds the creator for group chats; it is
  /// moved up in memory only. With none stored, a placeholder is added at
  /// [now] for an empty chat.
  static List<IsmChatMessageModel> withSingleConversationCreatedRow(
    List<IsmChatMessageModel> messages, {
    required int now,
  }) {
    IsmChatMessageModel? created;
    int? firstSentAt;
    final rest = <IsmChatMessageModel>[];
    for (final message in messages) {
      if (message.customType == IsmChatCustomMessageType.conversationCreated) {
        if (created == null || message.sentAt < created.sentAt) {
          created = message;
        }
        continue;
      }
      rest.add(message);
      if (firstSentAt == null || message.sentAt < firstSentAt) {
        firstSentAt = message.sentAt;
      }
    }
    final topAt = firstSentAt == null ? null : firstSentAt - 5;
    final IsmChatMessageModel row;
    if (created == null) {
      row = IsmChatMessageModel(
        body: '',
        customType: IsmChatCustomMessageType.conversationCreated,
        sentAt: topAt ?? now,
        sentByMe: true,
      );
    } else if (topAt != null && created.sentAt > topAt) {
      row = created.copyWith(sentAt: topAt);
    } else {
      row = created;
    }
    return rest..insert(0, row);
  }

  /// ListView is `reverse: true`, so index 0 is the newest row (including date
  /// separators). Used at tap time so quote-jump does not depend on a stale map.
  static int? reversedScrollIndexForMessageId(
    List<IsmChatMessageModel> messages, {
    required String messageId,
  }) {
    if (messageId.isEmpty || messages.isEmpty) {
      return null;
    }

    IsmChatMessageModel? target;
    for (final msg in messages) {
      if (msg.messageId == messageId) {
        target = msg;
        break;
      }
    }
    if (target == null) {
      return null;
    }

    var scrollId = messageId;
    if (target.isGridDisplayableMedia) {
      final chronological = messages
          .where((msg) => msg.customType != IsmChatCustomMessageType.date)
          .toList();
      final group = IsmChatMediaGridGrouping.collect(chronological, target);
      if (IsmChatMediaGridGrouping.shouldHide(group, target)) {
        final hostId = group.first.messageId;
        if (hostId != null && hostId.isNotEmpty) {
          scrollId = hostId;
        }
      }
    }

    for (var i = 0; i < messages.length; i++) {
      if (messages[messages.length - 1 - i].messageId == scrollId) {
        return i;
      }
    }
    return null;
  }

  Future<IsmChatResponseModel?> addReacton({required Reaction reaction}) async {
    final response = await _repository.addReacton(reaction: reaction);

    if (response == null) {
      return null;
    }
    if (response.hasError) {
      return response;
    }
    // Thread-only replies are kept in the panel, not in the DB map — patch live.
    IsmChatThreadController.deliverReactionChange(
      messageId: reaction.messageId,
      emojiKey: reaction.reactionType.value,
      added: true,
    );
    var hasStoredMessages = false;
    IsmChatMessageModel? changed;
    // Edit inside the per-conversation write queue (see deleteReacton).
    await IsmChatConfig.dbWrapper?.updateConversation(
      conversationId: reaction.conversationId,
      update: (conversation) {
        final allMessages = conversation?.messages;
        if (conversation == null || allMessages == null) return null;
        hasStoredMessages = true;
        MapEntry<String, IsmChatMessageModel>? entry;
        for (final candidate in allMessages.entries) {
          if (candidate.value.messageId == reaction.messageId) {
            entry = candidate;
            break;
          }
        }
        if (entry == null) return null;
        final message = entry.value;
        // Dedupe: MQTT may have already applied this reaction before HTTP
        // returned — see MessageReactionModel.addUserIfAbsent.
        final myUserId = IsmChatConfig.communicationConfig.userConfig.userId;
        var isEmoji = false;
        for (var x in message.reactions ?? <MessageReactionModel>[]) {
          if (x.emojiKey == reaction.reactionType.value) {
            x.addUserIfAbsent(myUserId);
            isEmoji = true;
            break;
          }
        }
        if (isEmoji == false) {
          message.reactions ??= [];
          message.reactions?.add(
            MessageReactionModel(
              emojiKey: reaction.reactionType.value,
              userIds: [myUserId],
            ),
          );
        }
        changed = message;
        return conversation.copyWith(
          messages: Map<String, IsmChatMessageModel>.from(allMessages)
            ..[entry.key] = message,
        );
      },
    );
    if (!hasStoredMessages) {
      if (IsmChatUtility.chatPageControllerRegistered) {
        await IsmChatUtility.chatPageController
            .getMessagesFromDB(reaction.conversationId);
      }
      return response;
    }
    final message = changed;
    if (message != null && IsmChatUtility.chatPageControllerRegistered) {
      final controller = IsmChatUtility.chatPageController
        ..didReactedLast = true;
      IsmChatThreadController.deliverMessageUpdate(message);
      await controller.getMessagesFromDB(reaction.conversationId);
    }

    return response;
  }

  Future<IsmChatResponseModel?> deleteReacton(
      {required Reaction reaction}) async {
    var response = await _repository.deleteReacton(reaction: reaction);
    if (response == null || response.hasError) {
      return null;
    }
    IsmChatThreadController.deliverReactionChange(
      messageId: reaction.messageId,
      emojiKey: reaction.reactionType.value,
      added: false,
    );

    var hasStoredMessages = false;
    IsmChatMessageModel? changed;
    // Edit the row inside the per-conversation write queue so an MQTT insert
    // landing meanwhile is not overwritten.
    await IsmChatConfig.dbWrapper?.updateConversation(
      conversationId: reaction.conversationId,
      update: (conversation) {
        final allMessages = conversation?.messages;
        if (conversation == null || allMessages == null) return null;
        hasStoredMessages = true;
        MapEntry<String, IsmChatMessageModel>? entry;
        for (final candidate in allMessages.entries) {
          if (candidate.value.messageId == reaction.messageId) {
            entry = candidate;
            break;
          }
        }
        if (entry == null) return null;
        final message = entry.value;
        var reactionMap = message.reactions ?? [];
        final myUserId = IsmChatConfig.communicationConfig.userConfig.userId;
        var isEmoji = false;
        for (var x in reactionMap) {
          if (x.emojiKey == reaction.reactionType.value &&
              x.userIds.length > 1) {
            // removeUser clears duplicates if a prior race left the same id twice
            x.removeUser(myUserId);
            isEmoji = true;
          }
        }
        if (isEmoji == false) {
          reactionMap
              .removeWhere((e) => e.emojiKey == reaction.reactionType.value);
        }
        message.reactions = reactionMap;
        changed = message;
        return conversation.copyWith(
          messages: Map<String, IsmChatMessageModel>.from(allMessages)
            ..[entry.key] = message,
        );
      },
    );

    if (!hasStoredMessages) {
      if (IsmChatUtility.chatPageControllerRegistered) {
        await IsmChatUtility.chatPageController
            .getMessagesFromDB(reaction.conversationId);
      }
      return response;
    }

    final message = changed;
    if (message != null && IsmChatUtility.chatPageControllerRegistered) {
      final controller = IsmChatUtility.chatPageController
        ..didReactedLast = true;
      IsmChatThreadController.deliverMessageUpdate(message);
      await controller.getMessagesFromDB(reaction.conversationId);
    }

    return response;
  }

  Future<List<UserDetails>?> getReacton({required Reaction reaction}) async =>
      await _repository.getReacton(reaction: reaction);

  Future<IsmChatResponseModel?> sendBroadcastMessage(
          {required bool showInConversation,
          required bool sendPushForNewConversationCreated,
          required bool notifyOnCompletion,
          required bool hideNewConversationsForSender,
          required String groupcastId,
          required int messageType,
          required bool encrypted,
          required String deviceId,
          required String body,
          required String notificationBody,
          required String notificationTitle,
          List<String>? searchableTags,
          String? parentMessageId,
          IsmChatMetaData? metaData,
          Map<String, dynamic>? events,
          String? customType,
          List<Map<String, dynamic>>? attachments,
          List<Map<String, dynamic>>? mentionedUsers,
          bool isLoading = false}) async =>
      await _repository.sendBroadcastMessage(
        showInConversation: showInConversation,
        sendPushForNewConversationCreated: sendPushForNewConversationCreated,
        notifyOnCompletion: notifyOnCompletion,
        hideNewConversationsForSender: hideNewConversationsForSender,
        groupcastId: groupcastId,
        messageType: messageType,
        encrypted: encrypted,
        deviceId: deviceId,
        body: body,
        notificationBody: notificationBody,
        notificationTitle: notificationTitle,
        attachments: attachments,
        customType: customType,
        events: events,
        isLoading: isLoading,
        mentionedUsers: mentionedUsers,
        metaData: metaData,
        parentMessageId: parentMessageId,
        searchableTags: searchableTags,
      );

  Future<String?> createBroadcastConversation({
    bool isLoading = false,
    List<String>? searchableTags,
    Map<String, dynamic>? metaData,
    required String groupcastTitle,
    required String groupcastImageUrl,
    String? customType,
    required List<String> membersId,
  }) async =>
      _repository.createBroadcastConversation(
        groupcastTitle: groupcastTitle,
        groupcastImageUrl: groupcastImageUrl,
        membersId: membersId,
        customType: customType,
        isLoading: isLoading,
        metaData: metaData,
        searchableTags: searchableTags,
      );

  Future<bool> updateMessage({
    required Map<String, dynamic> metaData,
    required bool isLoading,
    required String messageId,
    required String conversationId,
  }) async =>
      await _repository.updateMessage(
          metaData: metaData,
          isLoading: isLoading,
          messageId: messageId,
          conversationId: conversationId);

  Future<bool> editMessageText({
    required String messageId,
    required String conversationId,
    required String body,
    required List<String> searchableTags,
    required bool isLoading,
    Map<String, dynamic>? metaData,
  }) async =>
      _repository.editMessageText(
        messageId: messageId,
        conversationId: conversationId,
        body: body,
        searchableTags: searchableTags,
        isLoading: isLoading,
        metaData: metaData,
      );

  Future<List<MessageStatusModel>?> getMessageForStatus({
    required String conversationId,
    required List<String> messageIds,
    required bool isLoading,
  }) async =>
      await _repository.getMessageForStatus(
        conversationId: conversationId,
        messageIds: messageIds,
        isLoading: isLoading,
      );
}
