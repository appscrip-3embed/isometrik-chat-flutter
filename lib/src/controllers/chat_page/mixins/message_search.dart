part of '../chat_page_controller.dart';

/// In-chat message search (WhatsApp style).
///
/// The chat header turns into a search field, the composer into a match bar
/// (▲ older / ▼ newer, "2 of 5 matches") and matching text is highlighted in
/// the bubbles. Matches come from the server (`searchTag`, newest first), so
/// the newest match is "1" and the oldest is "N". Arrows scroll the chat to
/// the match, paging older history in when it is not loaded yet.
///
/// Host apps can open it with [startMessageSearch] and close it with
/// [closeMessageSearch].
mixin IsmChatPageMessageSearchMixin on GetxController {
  IsmChatPageController get _controller => this as IsmChatPageController;

  static const int _searchPageLimit = 20;

  /// Matches fetched in the background after the first page, so the total
  /// usually settles without the user scrolling. Further pages load when ▲
  /// reaches the last loaded match.
  static const int _searchPrefetchCap = 100;

  /// Older-history pages loaded at most to reach a match (20 messages each).
  static const int _searchJumpMaxOlderPages = 50;

  final RxBool _isInMessageSearch = false.obs;

  /// Whether the chat page shows the search header and match bar.
  bool get isInMessageSearch => _isInMessageSearch.value;

  final RxString _messageSearchQuery = ''.obs;

  /// Trimmed query whose matches are shown; drives bubble highlighting.
  /// Empty while nothing is searched.
  String get messageSearchQuery => _messageSearchQuery.value;

  final RxList<IsmChatMessageModel> _messageSearchMatches =
      <IsmChatMessageModel>[].obs;

  /// Matches for [messageSearchQuery], newest first.
  List<IsmChatMessageModel> get messageSearchMatches => _messageSearchMatches;

  final RxInt _activeMatchIndex = (-1).obs;

  /// Index into [messageSearchMatches] of the focused match, -1 for none.
  int get activeMatchIndex => _activeMatchIndex.value;

  final RxString _activeMatchMessageId = ''.obs;

  /// Message id of the focused match ('' for none).
  String get activeMatchMessageId => _activeMatchMessageId.value;

  final RxBool _isMessageSearchLoading = false.obs;

  /// First page of matches for the current query is loading.
  bool get isMessageSearchLoading => _isMessageSearchLoading.value;

  final RxBool _isJumpingToMatch = false.obs;

  /// The chat is paging / scrolling to the focused match.
  bool get isJumpingToMatch => _isJumpingToMatch.value;

  final RxBool _messageSearchHasMore = false.obs;

  /// The server may hold older matches than [messageSearchMatches].
  bool get messageSearchHasMore => _messageSearchHasMore.value;

  /// Search field text (kept apart from the composer and other pickers).
  late final TextEditingController messageSearchTextController =
      TextEditingController();

  late final FocusNode messageSearchFocusNode = FocusNode();

  final IsmChatDebounce _messageSearchDebounce = IsmChatDebounce();

  /// Bumped on every new query / close; stale responses compare against it.
  int _messageSearchGeneration = 0;

  /// Server offset for the next page (raw rows, before client-side filtering).
  int _messageSearchServerSkip = 0;

  bool _isFetchingMoreMatches = false;

  /// Bumped on every jump; an older jump stops when the user moved on.
  int _matchJumpGeneration = 0;

  /// ▲ is enabled.
  bool get canGoToOlderMatch =>
      activeMatchIndex < messageSearchMatches.length - 1 ||
      (messageSearchHasMore && messageSearchMatches.isNotEmpty);

  /// ▼ is enabled.
  bool get canGoToNewerMatch => activeMatchIndex > 0;

  /// Opens search mode on the chat page.
  void startMessageSearch() {
    if (_controller.conversation == null) return;
    _resetMessageSearchState();
    _controller
      ..isMessageSeleted = false
      ..showEmojiBoard = false
      ..showAttachmentBoard = false;
    _controller.selectedMessage.clear();
    if (_controller.showMentionUserList) {
      _controller.showMentionUserList = false;
    }
    _controller.messageFocusNode.unfocus();
    _isInMessageSearch.value = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isInMessageSearch) messageSearchFocusNode.requestFocus();
    });
    // Opened from an info screen: the chat route regains focus only after
    // the pop transition, which can swallow the first request.
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      if (_messageSearchDisposed || !isInMessageSearch) return;
      if (!messageSearchFocusNode.hasFocus &&
          messageSearchTextController.text.isEmpty) {
        messageSearchFocusNode.requestFocus();
      }
    });
  }

  /// Leaves search mode and drops matches and highlights.
  void closeMessageSearch() {
    if (!isInMessageSearch && messageSearchQuery.isEmpty) return;
    messageSearchFocusNode.unfocus();
    _resetMessageSearchState();
    _isInMessageSearch.value = false;
  }

  void _resetMessageSearchState() {
    _messageSearchGeneration++;
    _matchJumpGeneration++;
    _messageSearchDebounce.cancel();
    messageSearchTextController.clear();
    _messageSearchQuery.value = '';
    _messageSearchMatches.clear();
    _activeMatchIndex.value = -1;
    _activeMatchMessageId.value = '';
    _isMessageSearchLoading.value = false;
    _isJumpingToMatch.value = false;
    _messageSearchHasMore.value = false;
    _messageSearchServerSkip = 0;
    _isFetchingMoreMatches = false;
  }

  /// Search field `onChanged`.
  void onMessageSearchChanged(String text) {
    final query = text.trim();
    if (query.isEmpty) {
      _messageSearchDebounce.cancel();
      _messageSearchGeneration++;
      _matchJumpGeneration++;
      _messageSearchQuery.value = '';
      _messageSearchMatches.clear();
      _activeMatchIndex.value = -1;
      _activeMatchMessageId.value = '';
      _isMessageSearchLoading.value = false;
      _isJumpingToMatch.value = false;
      _messageSearchHasMore.value = false;
      return;
    }
    _isMessageSearchLoading.value = true;
    _messageSearchDebounce.run(
      () => unawaited(_runMessageSearch(query)),
      duration: const Duration(milliseconds: 400),
    );
  }

  /// Search field submit / keyboard search key: same as ▲ (next older match),
  /// or runs the query right away when it has not been searched yet.
  void onMessageSearchSubmitted(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    if (query != messageSearchQuery || isMessageSearchLoading) {
      _messageSearchDebounce.cancel();
      unawaited(_runMessageSearch(query));
      return;
    }
    unawaited(goToOlderMatch());
  }

  Future<void> _runMessageSearch(String query) async {
    final conversationId = _controller.conversation?.conversationId ?? '';
    if (conversationId.isEmpty || !isInMessageSearch) return;
    final generation = ++_messageSearchGeneration;
    _matchJumpGeneration++;
    _isMessageSearchLoading.value = true;
    _messageSearchServerSkip = 0;
    _isFetchingMoreMatches = false;

    final page = await _controller.viewModel.getChatMessagesPage(
      conversationId: conversationId,
      searchText: query,
      limit: _searchPageLimit,
    );
    if (generation != _messageSearchGeneration) return;

    List<IsmChatMessageModel> matches;
    if (page.rawCount == null) {
      // Offline / request failed: search what is already loaded.
      matches = IsmChatPageMessageSearchMixin.localMessageSearchMatches(
        _controller.messages,
        query,
      );
      _messageSearchHasMore.value = false;
    } else {
      matches = _dedupeMatches(page.messages);
      _messageSearchServerSkip = page.rawCount!;
      _messageSearchHasMore.value = page.rawCount! >= _searchPageLimit;
    }

    _messageSearchQuery.value = query;
    _messageSearchMatches.assignAll(matches);
    _isMessageSearchLoading.value = false;

    if (matches.isEmpty) {
      _activeMatchIndex.value = -1;
      _activeMatchMessageId.value = '';
      return;
    }
    unawaited(_focusMatch(0));
    unawaited(_prefetchMoreMatches(generation));
  }

  Future<void> _prefetchMoreMatches(int generation) async {
    while (generation == _messageSearchGeneration &&
        messageSearchHasMore &&
        messageSearchMatches.length < _searchPrefetchCap) {
      final added = await _fetchMoreMatches(generation);
      if (!added) return;
    }
  }

  /// Loads the next page of server matches. `false` when nothing more came.
  Future<bool> _fetchMoreMatches(int generation) async {
    if (_isFetchingMoreMatches || !messageSearchHasMore) return false;
    final conversationId = _controller.conversation?.conversationId ?? '';
    if (conversationId.isEmpty) return false;
    _isFetchingMoreMatches = true;
    try {
      final page = await _controller.viewModel.getChatMessagesPage(
        conversationId: conversationId,
        searchText: messageSearchQuery,
        limit: _searchPageLimit,
        skip: _messageSearchServerSkip,
      );
      if (generation != _messageSearchGeneration) return false;
      final rawCount = page.rawCount;
      if (rawCount == null) {
        // Keep "N+" so the user can retry with ▲.
        return false;
      }
      _messageSearchServerSkip += rawCount;
      _messageSearchHasMore.value = rawCount >= _searchPageLimit;
      final known = messageSearchMatches.map((e) => e.messageId).toSet();
      final fresh = _dedupeMatches(page.messages)
          .where((e) => !known.contains(e.messageId))
          .toList();
      if (fresh.isNotEmpty) _messageSearchMatches.addAll(fresh);
      return fresh.isNotEmpty || messageSearchHasMore;
    } finally {
      if (generation == _messageSearchGeneration) {
        _isFetchingMoreMatches = false;
      }
    }
  }

  /// ▲: next older match.
  Future<void> goToOlderMatch() async {
    if (messageSearchMatches.isEmpty) return;
    final next = activeMatchIndex + 1;
    if (next >= messageSearchMatches.length) {
      if (!messageSearchHasMore) return;
      final generation = _messageSearchGeneration;
      _isJumpingToMatch.value = true;
      // A background prefetch may already be on its way.
      for (var wait = 0; wait < 40 && _isFetchingMoreMatches; wait++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      if (next >= messageSearchMatches.length) {
        await _fetchMoreMatches(generation);
      }
      if (generation != _messageSearchGeneration) return;
      if (next >= messageSearchMatches.length) {
        _isJumpingToMatch.value = false;
        return;
      }
    }
    await _focusMatch(next);
  }

  /// ▼: next newer match.
  Future<void> goToNewerMatch() async {
    if (!canGoToNewerMatch) return;
    await _focusMatch(activeMatchIndex - 1);
  }

  Future<void> _focusMatch(int index) async {
    if (index < 0 || index >= messageSearchMatches.length) return;
    final messageId = messageSearchMatches[index].messageId ?? '';
    _activeMatchIndex.value = index;
    _activeMatchMessageId.value = messageId;
    if (messageId.isEmpty) return;

    final jump = ++_matchJumpGeneration;
    _isJumpingToMatch.value = true;
    try {
      await _controller.scrollToMessage(
        messageId,
        maxOlderPages: _searchJumpMaxOlderPages,
        shouldContinue: () => jump == _matchJumpGeneration,
      );
    } finally {
      if (jump == _matchJumpGeneration) _isJumpingToMatch.value = false;
    }
  }

  bool _messageSearchDisposed = false;

  /// Controller teardown (may run twice: onClose and dispose).
  void _disposeMessageSearch() {
    if (_messageSearchDisposed) return;
    _messageSearchDisposed = true;
    _messageSearchGeneration++;
    _matchJumpGeneration++;
    _messageSearchDebounce.cancel();
    messageSearchTextController.dispose();
    messageSearchFocusNode.dispose();
  }

  /// Text the search compares: caption for media, body otherwise.
  static String searchableText(IsmChatMessageModel message) {
    final caption = message.metaData?.caption ?? '';
    if (caption.trim().isNotEmpty) return caption;
    final type = message.customType;
    if (type == IsmChatCustomMessageType.text ||
        type == IsmChatCustomMessageType.reply ||
        type == IsmChatCustomMessageType.forward ||
        type == IsmChatCustomMessageType.link ||
        type == IsmChatCustomMessageType.socialLink) {
      return message.body;
    }
    return '';
  }

  /// Offline fallback: loaded [messages] (oldest first, as the chat keeps
  /// them) whose text contains [query], newest first.
  static List<IsmChatMessageModel> localMessageSearchMatches(
    List<IsmChatMessageModel> messages,
    String query,
  ) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return const [];
    final result = <IsmChatMessageModel>[];
    final seen = <String>{};
    for (var i = messages.length - 1; i >= 0; i--) {
      final message = messages[i];
      final id = message.messageId ?? '';
      if (id.isEmpty || !seen.add(id)) continue;
      if (searchableText(message).toLowerCase().contains(needle)) {
        result.add(message);
      }
    }
    return result;
  }

  List<IsmChatMessageModel> _dedupeMatches(List<IsmChatMessageModel> list) {
    final seen = <String>{};
    return list.where((e) {
      final id = e.messageId ?? '';
      return id.isNotEmpty && seen.add(id);
    }).toList();
  }
}
