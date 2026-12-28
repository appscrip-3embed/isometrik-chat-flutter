part of '../chat_conversations_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// Conversation operations mixin for IsmChatConversationsController.
///
/// This mixin contains methods related to conversation management including
/// fetching, updating, deleting, and searching conversations.
mixin IsmChatConversationsConversationOperationsMixin on GetxController {
  /// Gets the controller instance.
  IsmChatConversationsController get _controller =>
      this as IsmChatConversationsController;

  /// Hides self-chat rows when [IsmChatConversationProperties.enableSelfChat] is off.
  List<IsmChatConversationModel> _visibleConversations(
    Iterable<IsmChatConversationModel> source,
  ) {
    final list = source.toList();
    if (IsmChatProperties.conversationProperties.enableSelfChat) {
      return list;
    }
    return list.where((c) => !c.isSelfChat).toList();
  }

  /// Reload of the chat list from the database that is running now.
  Future<void>? _conversationsFromDbRun;
  bool _conversationsFromDbQueued = false;
  String? _queuedConversationsSearchTag;

  /// Retrieves conversations from the local database and updates the observable list.
  ///
  /// `searchTag`: Optional search term for filtering conversations.
  ///
  /// Single-flight with one trailing run: about 20 MQTT handlers call this,
  /// and each run decodes every stored conversation. Calls made while a run
  /// is in progress share its Future, which completes after one more run
  /// with the latest [searchTag], so callers still see fresh data.
  Future<void> getConversationsFromDB({
    String? searchTag,
  }) {
    _queuedConversationsSearchTag = searchTag;
    final running = _conversationsFromDbRun;
    if (running != null) {
      _conversationsFromDbQueued = true;
      return running;
    }
    final run = _runConversationsFromDB();
    _conversationsFromDbRun = run;
    return run;
  }

  Future<void> _runConversationsFromDB() async {
    try {
      do {
        _conversationsFromDbQueued = false;
        await _loadConversationsFromDB(
          searchTag: _queuedConversationsSearchTag,
        );
      } while (_conversationsFromDbQueued);
    } catch (e, st) {
      IsmChatLog.error('Loading conversations from DB failed: $e', st);
    } finally {
      _conversationsFromDbRun = null;
    }
  }

  Future<void> _loadConversationsFromDB({
    String? searchTag,
  }) async {
    // Rows changed after this point are newer than the data read below.
    final revision = _rowChanges.revision;
    // Summaries: list rows hold no message history (it is never shown here),
    // so loading the list no longer decodes every message of every chat.
    final dbConversations =
        await IsmChatConfig.dbWrapper?.getConversationSummaries() ?? [];

    if (dbConversations.isEmpty == true) {
      _controller.conversations.clear();
      IsmChatProperties.conversationProperties.conversationListEmptyOrNot
          ?.call(dbConversations.isEmpty);
      return;
    }
    // The current list stays on screen until the new one is assigned below;
    // clearing it first flashed an empty list during the preview repairs.

    // Recompute lastMessageDetails from stored messages when needed.
    // This fixes cases after app restart where conversation.lastMessageDetails
    // falls back to "Conversation created" even though real messages exist in DB.
    final updatedConversations = <IsmChatConversationModel>[];
    for (final conv in dbConversations) {
      // Only a chat whose preview is wrong is read in full, to rebuild it.
      final full = _previewNeedsRepair(conv)
          ? await IsmChatConfig.dbWrapper?.getConversation(
              conv.conversationId ?? '',
            )
          : null;
      final repaired = full == null ? null : _withRepairedPreview(full);
      // The row keeps the summary's messages: a list row needs no history.
      updatedConversations.add(
        repaired?.copyWith(messages: conv.messages) ?? conv,
      );
      if (repaired == null) continue;
      // Persist so next restart also shows correct preview. Repaired again
      // from the latest stored row (in the write queue): this snapshot can be
      // older, and saving its result would undo a newer preview.
      await IsmChatConfig.dbWrapper?.updateConversation(
        conversationId: conv.conversationId ?? '',
        update: (stored) =>
            stored == null ? null : _withRepairedPreview(stored),
      );
    }

    // A row changed while this snapshot was decoded is newer on screen. No
    // await between here and the assignment below.
    final onScreen = {
      for (final row in _controller.conversations) row.conversationId: row,
    };
    final latestConversations = [
      for (final row in updatedConversations)
        _rowChanges.isNewer(row.conversationId ?? '', revision)
            ? onScreen[row.conversationId] ?? row
            : row,
    ];
    _rowChanges.forgetUpTo(revision);

    // Build the list locally and publish it once: each assignment to the
    // observable list rebuilds the whole chat list.
    var list = _visibleConversations(
      latestConversations
          .map((conversation) => conversation.normalizeOpponentDetails()),
    );

    // Always apply search filter — previously skipped when length <= 1, so a
    // single non-matching chat never showed [searchPlaceholder].
    if (searchTag?.isNotEmpty == true) {
      final rawSearchText = (searchTag ?? '').trim().toLowerCase();
      final normalizedSearchText =
          rawSearchText.replaceAll(RegExp(r'\s+'), ' ');
      list = list.where((e) {
        if (e.isGroup == true) {
          return (e.conversationTitle ?? '').toLowerCase().contains(
                    normalizedSearchText,
                  ) ||
              (e.searchableTags?.cast<String>().any(
                        (x) => x.toLowerCase().contains(normalizedSearchText),
                      ) ??
                  false);
        }
        if (e.isSelfChat) {
          final label = e.selfChatDisplayName.toLowerCase();
          final yourself = IsmChatStrings.messageYourself.toLowerCase();
          return label.contains(normalizedSearchText) ||
              yourself.contains(normalizedSearchText) ||
              normalizedSearchText.contains(yourself);
        }
        final userName = (e.opponentDetails?.userName ?? '').toLowerCase();
        final firstName =
            (e.opponentDetails?.metaData?.firstName ?? '').toLowerCase();
        final lastName =
            (e.opponentDetails?.metaData?.lastName ?? '').toLowerCase();
        final identifier =
            (e.opponentDetails?.userIdentifier ?? '').toLowerCase();
        final fullName = '$firstName $lastName'.trim();
        final fullNameRev = '$lastName $firstName'.trim();
        final normalizedFullName =
            fullName.replaceAll(RegExp(r'\s+'), ' ').trim();
        final normalizedFullNameRev =
            fullNameRev.replaceAll(RegExp(r'\s+'), ' ').trim();

        return userName.contains(normalizedSearchText) ||
            identifier.contains(normalizedSearchText) ||
            firstName.contains(normalizedSearchText) ||
            lastName.contains(normalizedSearchText) ||
            normalizedFullName.contains(normalizedSearchText) ||
            normalizedFullNameRev.contains(normalizedSearchText);
      }).toList();
    }

    _controller.conversations = orderConversations(list);
    _controller.isConversationsLoading = false;

    IsmChatProperties.conversationProperties.conversationListEmptyOrNot
        ?.call(_controller.conversations.isEmpty);
  }

  /// Rows changed since a running reload read the database.
  final _rowChanges = IsmChatRowChangeTracker();

  /// Saves one conversation and updates its chat-list row right away.
  ///
  /// Reuse for a change to a single chat. A reload ([getConversationsFromDB])
  /// decodes every stored message of every chat, which can take seconds.
  ///
  /// - [show] changes the row on screen before anything is saved. Leave it out
  ///   to update the row once saved.
  /// - [save] makes the same change to the stored conversation, with the same
  ///   rules as [IsmChatDBWrapper.updateConversation].
  /// - [scope] picks the stored messages [save] receives (all by default).
  ///
  /// Only a row already in [conversations] changes, so an active search stays
  /// as it is. Returns the saved conversation, or null if nothing was written.
  Future<IsmChatConversationModel?> updateConversationRow({
    required String conversationId,
    required IsmChatConversationModel? Function(
      IsmChatConversationModel? stored,
    ) save,
    IsmChatConversationModel Function(IsmChatConversationModel row)? show,
    IsmChatMessageScope scope = IsmChatMessageScope.all,
  }) async {
    final shown = show != null && _replaceRow(conversationId, show);
    final startedAt = _rowChanges.revision;

    _rowChanges.begin(conversationId);
    IsmChatConversationModel? saved;
    var isLatest = false;
    try {
      saved = await IsmChatConfig.dbWrapper?.updateConversation(
        conversationId: conversationId,
        scope: scope,
        update: save,
      );
    } finally {
      isLatest = _rowChanges.end(conversationId, saved: saved != null);
      // Nothing was written: go back to the stored row. It can include
      // another save that finished while this one was running.
      if (saved == null &&
          (shown ||
              (isLatest && _rowChanges.isNewer(conversationId, startedAt)))) {
        _reloadWithSameFilter();
      }
    }
    if (saved == null || !isLatest || isClosed) return saved;

    // A preview repair needs the whole history; a scoped save loaded only a
    // few rows, so its row is repaired at the next list load instead.
    final repaired = scope.loadsAll ? _withRepairedPreview(saved) : null;
    final row = (repaired ?? saved).normalizeOpponentDetails();
    if (!_replaceRow(conversationId, (_) => row) &&
        _conversationsFromDbRun != null) {
      // Not on screen yet, and the running reload may have read it too early.
      _reloadWithSameFilter();
    }
    return saved;
  }

  /// Changes a chat-list row without saving it.
  ///
  /// Follow up with [updateConversationRow]: the next reload replaces a
  /// change that was never saved.
  void showConversationRow(
    String conversationId,
    IsmChatConversationModel Function(IsmChatConversationModel row) change,
  ) =>
      _replaceRow(conversationId, change);

  /// Reloads the list with the filter it was last loaded with.
  void _reloadWithSameFilter() {
    if (isClosed) return;
    unawaited(
      getConversationsFromDB(searchTag: _queuedConversationsSearchTag),
    );
  }

  /// Replaces one row and restores the list order.
  ///
  /// False when the row is not in the list, or [change] returned it as is.
  bool _replaceRow(
    String conversationId,
    IsmChatConversationModel Function(IsmChatConversationModel row) change,
  ) {
    final index = _controller.conversations
        .indexWhere((row) => row.conversationId == conversationId);
    if (conversationId.isEmpty || index == -1) return false;
    final row = _controller.conversations[index];
    final changed = change(row);
    if (identical(changed, row)) return false;
    final list = List<IsmChatConversationModel>.from(_controller.conversations)
      ..[index] = changed;
    _controller.conversations = orderConversations(list);
    return true;
  }

  /// Whether [message] can be the chat-list preview of [conversation].
  ///
  /// Date, block and status rows are part of the chat but not its last message.
  bool canPreviewMessage(
    IsmChatMessageModel message,
    IsmChatConversationModel? conversation,
  ) =>
      message.customType != IsmChatCustomMessageType.date &&
      message.customType != IsmChatCustomMessageType.conversationCreated &&
      message.customType != IsmChatCustomMessageType.block &&
      message.customType != IsmChatCustomMessageType.unblock &&
      !IsmChatConversationPinCoordinator.isStatusMessage(message) &&
      message.isVisibleInGroupChat(conversation);

  /// Whether [conv]'s list preview must be rebuilt from its messages.
  ///
  /// Reads only the preview and the stored row it points at, so a summary
  /// (see [IsmChatDBWrapper.getConversationSummaries]) answers it the same as
  /// the full conversation.
  bool _previewNeedsRepair(IsmChatConversationModel conv) {
    final messagesMap = conv.messages;
    final lastPreview = conv.lastMessageDetails;
    var needsRecompute = (lastPreview == null) ||
        (lastPreview?.customType ==
            IsmChatCustomMessageType.conversationCreated) ||
        (lastPreview?.customType == IsmChatCustomMessageType.block) ||
        (lastPreview?.customType == IsmChatCustomMessageType.unblock) ||
        (lastPreview?.action ==
                IsmChatActionEvents.messageDetailsUpdated.name &&
            lastPreview!.body.trim().isEmpty);

    if (!needsRecompute &&
        lastPreview != null &&
        messagesMap != null &&
        messagesMap.isNotEmpty) {
      final previewId = lastPreview.messageId.trim();
      if (previewId.isNotEmpty) {
        for (final row in messagesMap.values) {
          if ((row.messageId ?? '').trim() != previewId) continue;
          if (row.body.trim() != lastPreview.body.trim()) {
            needsRecompute = true;
          }
          break;
        }
      }
    }
    return needsRecompute;
  }

  /// [conv] with its preview rebuilt from its stored messages, or null when
  /// the preview is already right.
  IsmChatConversationModel? _withRepairedPreview(
    IsmChatConversationModel conv,
  ) {
    final messagesMap = conv.messages;
    final needsRecompute = _previewNeedsRepair(conv);

    // Empty [messages] is normal for chats not opened yet — keep API/DB preview.
    // Cleared chats null [lastMessageDetails] via [withClearedMessageHistory].
    if (!needsRecompute ||
        messagesMap == null ||
        messagesMap.isEmpty ||
        (conv.conversationId ?? '').isEmpty) {
      return null;
    }

    final messages = messagesMap.values.toList()
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));

    IsmChatMessageModel? lastReal;
    for (var i = messages.length - 1; i >= 0; i--) {
      final m = messages[i];
      if (!canPreviewMessage(m, conv)) continue;
      lastReal = m;
      break;
    }

    if (lastReal == null) return null;

    final base = conv.lastMessageDetails;
    final rebuilt = base != null
        ? base.copyWith(
            sentByMe: lastReal.sentByMe,
            senderId:
                lastReal.senderInfo?.userId ?? lastReal.initiatorId ?? '',
            senderName: lastReal.senderInfo?.userName ??
                lastReal.userName ??
                lastReal.initiatorName ??
                '',
            showInConversation: true,
            sentAt: lastReal.sentAt,
            messageType: lastReal.messageType?.value ?? 0,
            messageId: lastReal.messageId ?? '',
            conversationId:
                lastReal.conversationId ?? conv.conversationId ?? '',
            body: lastReal.body,
            mentionedUsers: lastReal.mentionedUsers ?? const [],
            customType: lastReal.customType,
            action: lastReal.action,
            deliverCount: lastReal.deliveredTo?.length ?? 0,
            deliveredTo: lastReal.deliveredTo ?? const <MessageStatus>[],
            readCount: lastReal.readBy?.length ?? 0,
            readBy: lastReal.readBy ?? const <MessageStatus>[],
            initiatorId: lastReal.initiatorId,
            members:
                lastReal.members?.map((e) => e.memberName ?? '').toList() ??
                    const <String>[],
            metaData: lastReal.metaData,
            audioOnly: lastReal.audioOnly,
            callDurations: lastReal.callDurations,
            meetingId: lastReal.meetingId,
            meetingType: lastReal.meetingType,
            isInvalidMessage: lastReal.isInvalidMessage,
          )
        : LastMessageDetails(
            showInConversation: true,
            sentAt: lastReal.sentAt,
            senderName: lastReal.senderInfo?.userName ??
                lastReal.userName ??
                lastReal.initiatorName ??
                '',
            senderId:
                lastReal.senderInfo?.userId ?? lastReal.initiatorId ?? '',
            messageType: lastReal.messageType?.value ?? 0,
            messageId: lastReal.messageId ?? '',
            conversationId:
                lastReal.conversationId ?? conv.conversationId ?? '',
            body: lastReal.body,
            mentionedUsers: lastReal.mentionedUsers ?? const [],
            deliverCount: lastReal.deliveredTo?.length ?? 0,
            readCount: lastReal.readBy?.length ?? 0,
            sentByMe: lastReal.sentByMe,
            customType: lastReal.customType,
            members:
                lastReal.members?.map((e) => e.memberName ?? '').toList() ??
                    const <String>[],
            action: lastReal.action,
            userId: lastReal.userId,
            initiatorId: lastReal.initiatorId,
            deliveredTo: lastReal.deliveredTo ?? const <MessageStatus>[],
            readBy: lastReal.readBy ?? const <MessageStatus>[],
            metaData: lastReal.metaData,
            audioOnly: lastReal.audioOnly,
            callDurations: lastReal.callDurations,
            meetingId: lastReal.meetingId,
            meetingType: lastReal.meetingType,
            isInvalidMessage: lastReal.isInvalidMessage,
          );

    return conv.copyWith(
      lastMessageDetails: rebuilt,
      lastMessageSentAt: lastReal.sentAt,
    );
  }

  /// Returns [conversations] in chat-list order.
  ///
  /// Newest message first, deleted users last, then the user's pinned chats on
  /// top ([IsmChatFeature.pinConversation]). The host's
  /// [IsmChatConfig.sortConversationWithIdentifier] row stays above all.
  List<IsmChatConversationModel> orderConversations(
    List<IsmChatConversationModel> conversations,
  ) {
    var list = List<IsmChatConversationModel>.from(conversations);
    if (list.length > 1) {
      int sortKey(IsmChatConversationModel c) =>
          c.lastMessageDetails?.sentAt ?? c.lastMessageSentAt ?? 0;
      // Stable, unlike List.sort: updating one row must not swap other rows
      // that share a time.
      mergeSort(
        list,
        compare: (a, b) => sortKey(b).compareTo(sortKey(a)),
      );
      final opponentEmptyData = <IsmChatConversationModel>[];
      final opponentData = <IsmChatConversationModel>[];
      for (var x in list) {
        if (x.isGroup == false &&
            !x.isSelfChat &&
            x.opponentDetails?.userId.isEmpty == true) {
          opponentEmptyData.add(x);
        } else {
          opponentData.add(x);
        }
      }
      opponentData.addAll(opponentEmptyData);
      list = IsmChatConversationPinCoordinator.pinnedFirst(opponentData);
    }

    if (IsmChatConfig.sortConversationWithIdentifier != null) {
      final target = IsmChatConfig.sortConversationWithIdentifier?.call();
      // Pinned identifier first, everything else in its existing order. (The
      // old comparator returned -1 for any pair, which is not a valid order.)
      list = [
        ...list.where((c) => c.opponentDetails?.userIdentifier == target),
        ...list.where((c) => c.opponentDetails?.userIdentifier != target),
      ];
    }
    return list;
  }

  /// Fetches chat conversations from the server and updates the local
  ///
  /// `skip`: Number of conversations to skip.
  /// `origin`: The origin of the API call (e.g., refresh, load more).
  /// `searchTag`: Optional search term for filtering conversations.
  /// Returns the page fetched from the server (used by [IsmChatPullToRefresh]
  /// to decide load-complete vs no-more-data).
  Future<List<IsmChatConversationModel>> getChatConversations({
    int skip = 0,
    ApiCallOrigin? origin,
    String? searchTag,
  }) async {
    // Keep reactive search flag in sync so empty-state shows searchPlaceholder.
    // - Explicit [searchTag] updates the query (including '' to clear).
    // - Pull-to-refresh clears search.
    // - Load-more keeps the current query and re-applies it locally.
    if (searchTag != null) {
      final trimmedSearch = searchTag.trim();
      _controller.searchConversationQuery = trimmedSearch;
      _controller.searchConversationTEC.value = TextEditingValue(
        text: trimmedSearch,
        selection: TextSelection.collapsed(offset: trimmedSearch.length),
      );
    } else if (origin == ApiCallOrigin.referesh) {
      _controller.searchConversationQuery = '';
      _controller.searchConversationTEC.clear();
    }

    final resolvedSearch = () {
      if (searchTag != null) {
        final t = searchTag.trim();
        return t.isEmpty ? null : t;
      }
      if (origin == ApiCallOrigin.loadMore &&
          _controller.searchConversationQuery.trim().isNotEmpty) {
        return _controller.searchConversationQuery.trim();
      }
      return null;
    }();

    // Internal refreshes (MQTT, reconnect, after a send) and pull-to-refresh
    // share one request: about 20 call sites trigger this and each run
    // re-syncs a page. A pull while a sync runs gets one trailing run, so it
    // still sees the latest server state.
    if ((origin == null || origin == ApiCallOrigin.referesh) &&
        skip == 0 &&
        resolvedSearch == null) {
      return _syncFirstConversationsPage();
    }
    return _fetchChatConversations(
      skip: skip,
      origin: origin,
      resolvedSearch: resolvedSearch,
    );
  }

  Future<List<IsmChatConversationModel>>? _firstPageSync;
  bool _firstPageSyncQueued = false;

  /// Single-flight with one trailing run, so a refresh requested while one
  /// is in flight still sees changes that happened after it started.
  Future<List<IsmChatConversationModel>> _syncFirstConversationsPage() {
    final running = _firstPageSync;
    if (running != null) {
      _firstPageSyncQueued = true;
      return running;
    }
    Future<List<IsmChatConversationModel>> run() async {
      try {
        var page = <IsmChatConversationModel>[];
        do {
          _firstPageSyncQueued = false;
          page = await _fetchChatConversations(
            skip: 0,
            origin: null,
            resolvedSearch: null,
          );
        } while (_firstPageSyncQueued);
        return page;
      } finally {
        _firstPageSync = null;
      }
    }

    final future = run();
    _firstPageSync = future;
    return future;
  }

  Future<List<IsmChatConversationModel>> _fetchChatConversations({
    required int skip,
    required ApiCallOrigin? origin,
    required String? resolvedSearch,
  }) async {
    if (_controller.conversations.isEmpty) {
      _controller.isConversationsLoading = true;
    }
    var chats = await _controller.viewModel.getChatConversations(
      skip: skip,
      searchTag: resolvedSearch,
    );

    if (IsmChatProperties.conversationModifier != null) {
      chats = await Future.wait(
        chats.map(
          (e) async => await IsmChatProperties.conversationModifier!(e),
        ),
      );
      await Future.wait(
        chats.map(
          (e) async =>
              await IsmChatConfig.dbWrapper?.createAndUpdateConversation(e),
        ),
      );
    }

    // Always fallback to local filtering.
    //
    // Reason:
    // - Server-side search may not support searching by full name (first + last)
    //   even though UI displays it.
    // - If API returns empty for queries like "liam theo", we should still be able
    //   to match cached conversations locally.
    await _controller.getConversationsFromDB(
      searchTag: resolvedSearch,
    );

    if (_controller.conversations.isEmpty) {
      _controller.isConversationsLoading = false;
    }
    return chats;
  }

  /// Fetches search results for chat conversations.
  ///
  /// `skip`: Number of conversations to skip.
  /// `origin`: The origin of the API call (e.g., refresh, load more).
  /// `chatLimit`: Maximum number of chat results to return.
  /// Returns the search page fetched from the server (used by
  /// [IsmChatPullToRefresh] to decide load-complete vs no-more-data).
  Future<List<IsmChatConversationModel>> getChatSearchConversations({
    int skip = 0,
    ApiCallOrigin? origin,
    int chatLimit = 20,
  }) async {
    if (_controller.searchConversationList.isEmpty) {
      _controller.isConversationsLoading = true;
    }

    final response = await _controller.viewModel.getChatConversations(
      skip: skip,
      chatLimit: chatLimit,
    );

    if (origin == ApiCallOrigin.loadMore) {
      // The next page goes after the ones shown; it used to replace them.
      final shown = {
        for (final c in _controller.searchConversationList) c.conversationId,
      };
      _controller.searchConversationList = [
        ..._controller.searchConversationList,
        ...response.where((c) => !shown.contains(c.conversationId)),
      ];
    } else {
      _controller.searchConversationList = response;
    }
    _controller.isConversationsLoading = false;
    return response;
  }

  /// Retrieves the conversation ID for a given user ID.
  ///
  /// `userId`: The ID of the user to find the conversation for.
  String getConversationId(String userId) {
    // Groups do not have a unique opponentDetails.userId — matching only on
    // userId would return the first group that shares a member, which breaks
    // when multiple groups contain the same person.
    final conversation = _controller.conversations.firstWhere(
      (element) =>
          element.isGroup != true && element.opponentDetails?.userId == userId,
      orElse: IsmChatConversationModel.new,
    );

    if (conversation.conversationId == null) {
      return '';
    }
    return conversation.conversationId ?? '';
  }

  /// Retrieves a conversation model based on the conversation ID.
  ///
  /// `conversationId`: The ID of the conversation to retrieve.
  IsmChatConversationModel? getConversation(String conversationId) {
    final conversation = _controller.conversations.firstWhere(
        (element) => element.conversationId == conversationId,
        orElse: IsmChatConversationModel.new);

    if (conversation.conversationId == null) {
      return null;
    }
    return conversation;
  }

  /// Deletes a chat based on the conversation ID
  ///
  /// `conversationId`: The ID of the conversation to delete.
  /// `deleteFromServer`: Indicates if the chat should be deleted from the server.
  /// `shouldUpdateLocal`: Indicates if the local database should be updated.
  Future<void> deleteChat(
    String? conversationId, {
    bool deleteFromServer = true,
    bool shouldUpdateLocal = true,
    /// When true (e.g. after [IsmChatLeaveGroupMode.deleteForMe]), still remove
    /// from local DB and the list if the server delete fails — common after leave.
    bool removeLocalEvenIfServerFails = false,
  }) async {
    if (conversationId.isNullOrEmpty) return;

    var serverDeleteOk = true;
    if (deleteFromServer) {
      final response =
          await _controller.viewModel.deleteChat(conversationId ?? '');
      serverDeleteOk = response != null && !response.hasError;
      if (!serverDeleteOk && !removeLocalEvenIfServerFails) {
        return;
      }
    }
    if (shouldUpdateLocal) {
      final isCurrentConversation =
          _controller.currentConversationId == conversationId;
      if (isCurrentConversation) {
        _controller.currentConversation = null;
        _controller.currentConversationId = '';
        _controller.isRenderChatPageaScreen = IsRenderChatPageScreen.none;
        if (IsmChatUtility.chatPageControllerRegistered) {
          final chatPageController = IsmChatUtility.chatPageController;
          chatPageController
            ..messages.clear()
            ..conversation = null
            ..isMessageSeleted = false
            ..selectedMessage.clear()
            ..closeOverlay();
        }
      }
      await IsmChatConfig.dbWrapper?.removeConversation(conversationId ?? '');
      final remaining = _controller.conversations
          .where((c) => c.conversationId != conversationId)
          .toList();
      _controller.conversations = remaining;
      await _controller.getConversationsFromDB();
      if (deleteFromServer && serverDeleteOk) {
        await _controller.getChatConversations();
      }
    }
  }

  /// Clears all messages in a conversation.
  ///
  /// `conversationId`: The ID of the conversation to clear messages from.
  ///  `fromServer`: Indicates if the clear action should be performed on the server.
  Future<void> clearAllMessages(String? conversationId,
      {bool fromServer = true}) async {
    if (conversationId == null || conversationId.isEmpty) {
      return;
    }
    return _controller.viewModel
        .clearAllMessages(conversationId, fromServer: fromServer);
  }

  /// Updates the current conversation with new details.
  ///
  /// `conversation`: The conversation model to update.
  ///
  /// Reusability note:
  /// - Used both when **switching** chats and when **patching** the open chat
  ///   (e.g. unblock clears `messagingDisabled`).
  /// - Only clear the in-memory message list when the conversation id changes.
  ///   Clearing on same-id metadata updates caused a brief empty-state flash
  ///   ("This is the beginning of your chat history...") after unblock.
  Future<void> updateLocalConversation(
      IsmChatConversationModel conversation) async {
    final normalizedConversation = conversation.normalizeOpponentDetails();
    final previousConversationId = _controller.currentConversationId;
    final nextConversationId = normalizedConversation.conversationId ?? '';
    final isSwitchingConversation =
        previousConversationId != nextConversationId;

    _controller.currentConversation = normalizedConversation;
    _controller.currentConversationId = nextConversationId;

    // The chat page controller is often reused (especially on web). Point it
    // at the newly selected conversation *immediately* so any in-flight
    // `getConverstaionDetails` for a previously exited group cannot win the
    // race and keep using the old conversationId.
    if (IsmChatUtility.chatPageControllerRegistered) {
      final chatPage = IsmChatUtility.chatPageController;
      if (isSwitchingConversation) {
        chatPage
          ..conversation = normalizedConversation
          ..isActionAllowed = false
          ..isCoverationApiDetails = true
          ..canCallCurrentApi = false
          ..messages.clear();
      } else {
        // Same open chat: keep the visible message list; only refresh metadata.
        chatPage.conversation = normalizedConversation.copyWith(
          messages: normalizedConversation.messages ??
              chatPage.conversation?.messages,
        );
      }
    }

    // Persist metadata against the latest stored row, inside the write
    // queue. The caller's copy (often the chat-list snapshot) can be older
    // than the local DB: saving its messages as-is erased rows MQTT inserted since,
    // and a metadata-only patch without messages wiped them all.
    await IsmChatConfig.dbWrapper?.updateConversation(
      conversationId: nextConversationId,
      update: (stored) {
        // The caller's copy can hold an old pin, or none at all (conversation
        // details, notifications), so the stored pin always wins.
        final next = normalizedConversation.copyWith(
          isPinned: stored?.isPinned,
          pinnedAt: stored?.pinnedAt,
          markedUnreadMessageId: stored?.markedUnreadMessageId,
        );
        final storedMessages = stored?.messages;
        if (storedMessages == null || storedMessages.isEmpty) {
          return next;
        }
        return next.copyWith(
          messages: {
            ...?normalizedConversation.messages,
            ...storedMessages,
          },
        );
      },
    );
  }

  /// Updates a conversation's metadata on the server.
  ///
  /// `conversationId`: The ID of the conversation to update.
  /// `metaData`: The new metadata for the conversation.
  /// `isLoading`: Indicates if loading should be shown.
  Future<void> updateConversation({
    required String conversationId,
    required IsmChatMetaData metaData,
    bool includeNullBlockedMessage = false,
    bool isLoading = false,
  }) async {
    final response = await _controller.viewModel.updateConversation(
      conversationId: conversationId,
      metaData: metaData,
      includeNullBlockedMessage: includeNullBlockedMessage,
      isLoading: isLoading,
    );
    if (response?.hasError == false) {
      await _controller.getChatConversations();
    }
  }

  /// Updates the settings of a conversation.
  ///
  /// `conversationId`: The ID of the conversation to update.
  /// `events`: The events to update in the conversation.
  /// `isLoading`: Indicates if loading should be shown.
  Future<void> updateConversationSetting({
    required String conversationId,
    required IsmChatEvents events,
    bool isLoading = false,
  }) async {
    await _controller.viewModel.updateConversationSetting(
      conversationId: conversationId,
      events: events,
      isLoading: isLoading,
    );
  }

  /// Updates push-notification (mute) settings for a conversation.
  ///
  /// `pushNotification`: `true` to enable notifications, `false` to mute.
  Future<bool> updateConversationNotifications({
    required String conversationId,
    required bool pushNotification,
    bool isLoading = false,
  }) async {
    final response =
        await _controller.viewModel.updateConversationNotifications(
      conversationId: conversationId,
      pushNotification: pushNotification,
      isLoading: isLoading,
    );
    if (response == null || response.hasError) {
      return false;
    }
    await _syncLocalPushNotifications(
      conversationId: conversationId,
      pushNotifications: pushNotification,
    );
    return true;
  }

  /// Conversations with a pin request in flight.
  final Set<String> _pinRequests = {};

  /// Pins or unpins a conversation for the signed-in user only.
  ///
  /// Requires [IsmChatFeature.pinConversation]. Pinning a conversation that is
  /// already pinned moves it to the top of the pinned group. The list changes
  /// only after the server accepts. Returns whether it did.
  Future<bool> updateConversationPin({
    required String conversationId,
    required bool isPinned,
    bool isLoading = false,
  }) async {
    if (!IsmChatConversationPinCoordinator.isEnabled) {
      IsmChatLog.error(
        'updateConversationPin ignored: add IsmChatFeature.pinConversation to '
        'IsmChatPageProperties.features',
      );
      return false;
    }
    final id = conversationId.trim();
    // One request per chat, so a double tap cannot leave the two out of order.
    if (id.isEmpty || !_pinRequests.add(id)) return false;
    try {
      final response = await _controller.viewModel.updateConversationPin(
        conversationId: id,
        isPinned: isPinned,
        isLoading: isLoading,
      );
      if (response == null || response.hasError) {
        IsmChatUtility.showToast(
          isPinned
              ? IsmChatStrings.pinConversationFailed
              : IsmChatStrings.unpinConversationFailed,
        );
        // The server disagrees with the local state, e.g. the chat was
        // already unpinned on another device.
        if (response?.errorCode == 400) {
          IsmChatConversationPinCoordinator.refreshFromServer();
        }
        return false;
      }
      await IsmChatConversationPinCoordinator.applyChange(
        conversationId: id,
        isPinned: isPinned,
      );
      return true;
    } finally {
      _pinRequests.remove(id);
    }
  }

  /// Persists mute / push-notification setting across DB, list, and open chat.
  Future<void> _syncLocalPushNotifications({
    required String conversationId,
    required bool pushNotifications,
  }) async {
    var fallback = getConversation(conversationId);
    if (fallback == null &&
        IsmChatUtility.chatPageControllerRegistered &&
        IsmChatUtility.chatPageController.conversation?.conversationId ==
            conversationId) {
      fallback = IsmChatUtility.chatPageController.conversation;
    }

    IsmChatConversationModel? apply(IsmChatConversationModel? stored) {
      final conversation = stored ?? fallback;
      if (conversation == null) return null;
      final currentUserId =
          IsmChatConfig.communicationConfig.userConfig.userId.trim();
      final updatedMembers = (conversation.members ?? const <UserDetails>[])
          .map(
            (member) => member.userId.trim() == currentUserId
                ? member.copyWith(pushNotification: pushNotifications)
                : member,
          )
          .toList();
      return conversation.copyWith(
        pushNotifications: pushNotifications,
        members: updatedMembers.isEmpty ? conversation.members : updatedMembers,
        config: (conversation.config ??
                ConversationConfigModel(
                  typingEvents: true,
                  readEvents: true,
                  pushNotifications: pushNotifications,
                ))
            .copyWith(pushNotifications: pushNotifications),
      );
    }

    final db = IsmChatConfig.dbWrapper;
    final updated = db == null
        ? apply(null)
        : await db.updateConversation(
            conversationId: conversationId,
            update: apply,
          );
    if (updated == null) return;

    final index = _controller.conversations
        .indexWhere((e) => e.conversationId == conversationId);
    if (index != -1) {
      final list =
          List<IsmChatConversationModel>.from(_controller.conversations);
      list[index] = updated;
      _controller.conversations = list;
    }

    if (_controller.currentConversationId == conversationId) {
      _controller.currentConversation = updated;
    }

    if (IsmChatUtility.chatPageControllerRegistered) {
      final chatController = IsmChatUtility.chatPageController;
      if (chatController.conversation?.conversationId == conversationId) {
        chatController.conversation = updated;
      }
    }
  }

  int _groupAdminCount(IsmChatConversationModel conversation) {
    final count =
        (conversation.members ?? []).where((member) => member.isAdmin).length;
    if (count == 0 && _isCurrentUserGroupAdmin(conversation)) {
      return 1;
    }
    return count;
  }

  bool _isCurrentUserGroupAdmin(IsmChatConversationModel conversation) =>
      conversation.usersOwnDetails?.isAdmin ??
      (conversation.members ?? []).any(
        (member) =>
            member.userId ==
                IsmChatConfig.communicationConfig.userConfig.userId &&
            member.isAdmin,
      );

  Future<void> showExitGroupDialog(
    IsmChatConversationModel conversation, [
    bool askToLeave = false,
  ]) async {
    final adminCount = _groupAdminCount(conversation);
    final isUserAdmin = _isCurrentUserGroupAdmin(conversation);
    if (adminCount == 1 && !askToLeave && isUserAdmin) {
      // Only-admin warning — same presenter path as Group Info exit.
      await IsmChatConfirmationHelper.present(
        IsmChatConfirmationRequest(
          type: IsmChatConfirmationType.exitGroupOnlyAdmin,
          title: IsmChatStrings.onlyAdminTitle,
          body: IsmChatStrings.youAreOnlyAdmin,
          conversation: conversation,
          cancelLabel: IsmChatStrings.assignAdmin,
          actions: [
            IsmChatConfirmationAction(
              id: IsmChatConfirmationActionId.exitGroup,
              isDestructive: true,
              label: IsmChatStrings.exit,
              onPressed: () => showExitGroupDialog(conversation, true),
            ),
          ],
        ),
      );
      return;
    }

    await IsmChatConfirmationHelper.present(
      IsmChatConfirmationRequest(
        type: IsmChatConfirmationType.exitGroup,
        title: IsmChatStrings.exitGroupTitle(conversation.chatName),
        body: IsmChatStrings.exitGroupBody,
        conversation: conversation,
        actions: [
          IsmChatConfirmationAction(
            id: IsmChatConfirmationActionId.exitGroup,
            isDestructive: true,
            label: IsmChatStrings.leaveGroup,
            onPressed: () async => leaveGroup(
              conversation: conversation,
              adminCount: adminCount,
              isUserAdmin: isUserAdmin,
              mode: IsmChatLeaveGroupMode.keepHistory,
            ),
          ),
          IsmChatConfirmationAction(
            id: IsmChatConfirmationActionId.leaveGroupAndDeleteForMe,
            isDestructive: true,
            label: IsmChatStrings.leaveAndDeleteForMe,
            onPressed: () async => leaveGroup(
              conversation: conversation,
              adminCount: adminCount,
              isUserAdmin: isUserAdmin,
              mode: IsmChatLeaveGroupMode.deleteForMe,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> leaveGroup({
    required IsmChatConversationModel conversation,
    required int adminCount,
    required bool isUserAdmin,
    IsmChatLeaveGroupMode mode = IsmChatLeaveGroupMode.keepHistory,
  }) async {
    final conversationId = conversation.conversationId ?? '';
    if (conversationId.isEmpty) {
      return;
    }

    if (IsmChatUtility.chatPageControllerRegistered &&
        IsmChatUtility.chatPageController.conversation?.conversationId ==
            conversationId) {
      await IsmChatUtility.chatPageController.leaveGroup(
        adminCount: adminCount,
        isUserAdmin: isUserAdmin,
        mode: mode,
      );
      return;
    }

    if (adminCount == 1 && isUserAdmin) {
      final members = (conversation.members ?? [])
          .where((member) => !member.isAdmin)
          .toList();
      if (members.isNotEmpty) {
        final member = members[Random().nextInt(members.length)];
        final didPromote = await _controller.viewModel.makeAdmin(
          memberId: member.userId,
          conversationId: conversationId,
          isLoading: true,
        );
        if (!didPromote) {
          return;
        }
      }
    }

    final didLeft = await _controller.viewModel.leaveConversation(
      conversationId,
      isLoading: true,
      mode: mode,
    );
    if (!didLeft) {
      return;
    }

    await IsmChatLeaveGroupCoordinator.applyPostLeaveLocalState(
      conversationId: conversationId,
      mode: mode,
    );

    // Only leave keeps the chat open read-only; only clear for leave-and-delete.
    final isCurrentConversation =
        _controller.currentConversationId == conversationId;
    if (isCurrentConversation && mode == IsmChatLeaveGroupMode.deleteForMe) {
      _controller.currentConversation = null;
      _controller.currentConversationId = '';
      _controller.isRenderChatPageaScreen = IsRenderChatPageScreen.none;
      if (IsmChatUtility.chatPageControllerRegistered) {
        final chatPageController = IsmChatUtility.chatPageController;
        chatPageController
          ..messages.clear()
          ..conversation = null
          ..isMessageSeleted = false
          ..selectedMessage.clear()
          ..closeOverlay();
      }
    }
  }

  /// Filters suggestions based on the search query.
  ///
  /// `query`: The search query to filter suggestions.
  void onSearch(String query) {
    if (query.trim().isEmpty) {
      _controller.suggestions = _controller.conversations;
    } else {
      _controller.suggestions = _controller.conversations
          .where(
            (e) =>
                e.chatName.didMatch(query) ||
                (e.isSelfChat &&
                    IsmChatStrings.messageYourself.didMatch(query)) ||
                e.lastMessageDetails!.body.didMatch(query),
          )
          .toList();
    }
  }

  IsmChatConversationModel? _findSelfChatInList(
    Iterable<IsmChatConversationModel> list,
  ) {
    for (final c in list) {
      if (c.isSelfChat && (c.conversationId ?? '').isNotEmpty) {
        return c;
      }
    }
    return null;
  }

  /// Calls `POST /chat/conversation` with `selfChat: true`. No-op when the
  /// feature flag is off.
  Future<IsmChatConversationModel?> createSelfChat({
    bool isLoading = true,
  }) async {
    if (!IsmChatProperties.conversationProperties.enableSelfChat) {
      return null;
    }
    return _controller.commonController.createSelfChat(isLoading: isLoading);
  }

  /// Opens the user's self chat. Reuses an existing row when present;
  /// otherwise navigates with [IsmChatConversationModel.selfChatPlaceholder]
  /// and creates on the API at first send (see send path `createConversation`).
  Future<void> openSelfChat({bool isLoading = true}) async {
    if (!IsmChatProperties.conversationProperties.enableSelfChat) {
      return;
    }

    var conversation =
        _findSelfChatInList(_controller.conversations) ??
            _findSelfChatInList(
              await IsmChatConfig.dbWrapper?.getAllConversations() ??
                  const [],
            );

    if (conversation == null) {
      final cached = _controller.userDetails;
      final configName =
          IsmChatConfig.communicationConfig.userConfig.userName?.trim() ?? '';
      final hasDisplayName = cached != null &&
          (cached.displayName.trim().isNotEmpty || cached.profileUrl.isNotEmpty);
      if (!hasDisplayName && configName.isEmpty) {
        await _controller.getUserData();
      }
      conversation = IsmChatConversationModel.selfChatPlaceholder();
    }

    await _controller.updateLocalConversation(
      conversation.normalizeOpponentDetails(),
    );
    await _controller.goToChatPage();
  }
}
