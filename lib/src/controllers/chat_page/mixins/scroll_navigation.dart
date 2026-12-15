part of '../chat_page_controller.dart';
// coverage:ignore-file
// Scroll-to-index / AutoScrollController UI glue.

/// Scroll and navigation mixin for IsmChatPageController.
///
/// This mixin handles scroll listeners, scroll operations,
/// and navigation-related functionality.
mixin IsmChatPageScrollNavigationMixin on GetxController {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  /// How close to the oldest edge (maxScrollExtent on a reverse list) before
  /// we request the next page of older messages.
  static const double _olderMessagesLoadThresholdPx = 80;

  DateTime? _lastOlderMessagesRequestAt;

  ScrollPosition? get _messagesScrollPosition {
    final positions = _controller.messagesScrollController.positions;
    if (positions.length == 1) return positions.first;
    // Multiple attached views (stacked chat routes) — prefer the last attached
    // one, but pagination should prefer [handleMessagesScrollNotification].
    if (positions.isEmpty) return null;
    return positions.last;
  }

  ScrollPosition? get _searchScrollPosition {
    final positions = _controller.searchMessageScrollController.positions;
    if (positions.isEmpty) return null;
    return positions.length == 1 ? positions.first : positions.last;
  }

  /// Sets up scroll listeners for messages and search.
  ///
  /// Pagination for the main message list is primarily driven by
  /// [handleMessagesScrollNotification] on the visible message list so stacked
  /// chat pages (shared [messagesScrollController]) still load older messages
  /// correctly when returning to a lower route.
  void _scrollListener() async {
    if (!_controller.hasAttachedMessagesScrollListener) {
      _controller.hasAttachedMessagesScrollListener = true;
      _controller.messagesScrollController.addListener(
        () async {
          if (_controller.holdController?.isCompleted == true &&
              _controller.messageHoldOverlayEntry != null) {
            _controller.closeOverlay();
          }
          if (_controller.showAttachment) {
            await _controller.fabAnimationController?.reverse();
            if (_controller.fabAnimationController?.isDismissed == true) {
              removeAttachmentOverlay();
            }
            _controller.showAttachment = false;
          }

          // Keep keyboard focus while scrolling/sending; only collapse emoji panel.
          if (_controller.showEmojiBoard) {
            _controller.showEmojiBoard = false;
          }

          final position = _messagesScrollPosition;
          if (position == null) return;

          _controller.showDownSideButton =
              IsmChatDimens.percentHeight(1) * 0.3 < position.pixels;

          // Fallback pagination when only one scroll view is attached.
          if (_controller.messagesScrollController.positions.length == 1) {
            _maybeLoadOlderMessages(position.pixels, position.maxScrollExtent);
          }
        },
      );
    }

    if (!_controller.hasAttachedSearchScrollListener) {
      _controller.hasAttachedSearchScrollListener = true;
      _controller.searchMessageScrollController.addListener(
        () {
          final position = _searchScrollPosition;
          if (position == null) return;
          if (position.pixels >=
              position.maxScrollExtent - _olderMessagesLoadThresholdPx) {
            _controller.searchedMessages(
              _controller.textEditingController.text,
              fromScrolling: true,
            );
          }
        },
      );
    }
  }

  /// Handles scroll metrics from the *visible* messages [ListView].
  ///
  /// Prefer this over [ScrollController.position] when chat pages are stacked:
  /// the shared controller can be attached to more than one list, and
  /// `.position` / the wrong `positions` entry will skip older-message loads.
  bool handleMessagesScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;

    if (notification is ScrollUpdateNotification ||
        notification is OverscrollNotification ||
        notification is ScrollEndNotification) {
      if (_controller.holdController?.isCompleted == true &&
          _controller.messageHoldOverlayEntry != null) {
        _controller.closeOverlay();
      }
      if (_controller.showAttachment) {
        unawaited(_dismissAttachmentOnScroll());
      }
      if (_controller.showEmojiBoard) {
        _controller.showEmojiBoard = false;
      }
      // Only a user drag closes the attachment panel; autoscroll for an
      // incoming message must not.
      if (_controller.showAttachmentBoard &&
          notification is ScrollUpdateNotification &&
          notification.dragDetails != null) {
        _controller.showAttachmentBoard = false;
      }

      final metrics = notification.metrics;
      _controller.showDownSideButton =
          IsmChatDimens.percentHeight(1) * 0.3 < metrics.pixels;
      _maybeLoadOlderMessages(metrics.pixels, metrics.maxScrollExtent);
    }
    return false;
  }

  Future<void> _dismissAttachmentOnScroll() async {
    await _controller.fabAnimationController?.reverse();
    if (_controller.fabAnimationController?.isDismissed == true) {
      removeAttachmentOverlay();
    }
    _controller.showAttachment = false;
  }

  void _maybeLoadOlderMessages(double pixels, double maxScrollExtent) {
    if (_controller.hasReachedOldestMessage) return;
    // Reverse list: older history is toward maxScrollExtent.
    if (pixels < maxScrollExtent - _olderMessagesLoadThresholdPx) {
      return;
    }
    final now = DateTime.now();
    final last = _lastOlderMessagesRequestAt;
    if (last != null &&
        now.difference(last) < const Duration(milliseconds: 400)) {
      return;
    }
    _lastOlderMessagesRequestAt = now;
    unawaited(_controller.getMessagesFromAPI(forPagination: true));
  }

  /// When the first page fills memory but the list still cannot scroll, scroll
  /// notifications never fire — load one older page after open.
  Future<void> maybePrefetchOlderMessagesAfterOpen(
    String conversationId, {
    int? openGeneration,
  }) async {
    if (conversationId.isEmpty) return;
    await SchedulerBinding.instance.endOfFrame;
    if (openGeneration != null &&
        openGeneration != _controller.chatOpenGeneration) {
      return;
    }
    if ((_controller.conversation?.conversationId ?? '') != conversationId) {
      return;
    }
    if (_controller.postOpenOlderPrefetchConversationId == conversationId) {
      return;
    }
    if (_controller.canCallCurrentApi) return;
    // Short first page already proved there is nothing older.
    if (_controller.hasReachedOldestMessage) return;

    final position = _messagesScrollPosition;
    if (position == null) return;
    final maxExtent = position.maxScrollExtent;
    if (maxExtent > _olderMessagesLoadThresholdPx) return;

    _controller.postOpenOlderPrefetchConversationId = conversationId;
    await _controller.getMessagesFromAPI(forPagination: true);
  }

  /// Sets up input controllers and focus node listeners.
  void _intputAndFocustNode() {
    if (_controller._inputListenersAdded) return;
    _controller._inputListenersAdded = true;
    if (IsmChatProperties.chatPageProperties.features
        .contains(IsmChatFeature.audioMessage)) {
      _controller.chatInputController.addListener(() {
        _controller.showSendButton =
            _controller.chatInputController.text.isNotEmpty;
      });
    } else {
      _controller.showSendButton = true;
    }

    _controller.messageFocusNode.addListener(
      () {
        if (_controller.messageFocusNode.hasFocus) {
          // The keyboard takes the panel's place; IsmChatComposerPanelSlot
          // keeps the panel on screen until the keyboard is up.
          _controller.showEmojiBoard = false;
          _controller.showAttachmentBoard = false;
        }
        // conversation is null right after leaving a group.
        final conversation = _controller.conversation;
        if (conversation == null) return;
        IsmChatProperties.chatPageProperties.meessageFieldFocusNode?.call(
            IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
            conversation,
            _controller.messageFocusNode.hasFocus);
      },
    );
  }

  /// Initializes animation controllers for hold gestures.
  void _startAnimated() {
    // Recreated on every chat open; release the previous one.
    _controller.holdController?.dispose();
    _controller.holdController = AnimationController(
      vsync: _controller,
      duration: IsmChatConstants.transitionDuration,
    );
    _controller.holdAnimation = CurvedAnimation(
      parent: _controller.holdController!,
      curve: Curves.easeInOutCubic,
    );
  }

  /// Closes the message overlay.
  void closeOverlay() async {
    if (_controller.holdController != null &&
        _controller.messageHoldOverlayEntry != null) {
      await _controller.holdController?.reverse();
      if (_controller.holdController?.isDismissed == true) {
        removeMessageHoldOverlay();
      }
    }
    _controller.closeAttachmentOverlayForWeb();
  }

  /// Closes the attachment overlay for web.
  void closeAttachmentOverlayForWeb() async {
    if (_controller.fabAnimationController != null &&
        _controller.attchmentOverlayEntry != null) {
      await _controller.fabAnimationController?.reverse();
      if (_controller.fabAnimationController?.isDismissed == true &&
          _controller.attchmentOverlayEntry != null) {
        removeAttachmentOverlay();
        // Closed now, whatever the flag said: toggling it re-opened the
        // panel state when it was already false.
        _controller.showAttachment = false;
      }
    }
  }

  /// Takes the web attachment overlay off screen at once and forgets it.
  ///
  /// Every removal must clear [IsmChatPageController.attchmentOverlayEntry]:
  /// the scroll handlers removed the entry but kept it, so
  /// [IsmChatPageController.hasOverlay] stayed true and the message list
  /// stayed behind its AbsorbPointer until the page was reopened, and the
  /// next close removed the entry again, which throws.
  void removeAttachmentOverlay() {
    final entry = _controller.attchmentOverlayEntry;
    if (entry == null) return;
    _controller.attchmentOverlayEntry = null;
    _removeAndDisposeOverlayEntry(entry, 'attachment_overlay_remove_failed');
  }

  /// Takes the message focus-menu overlay (web) off screen at once and
  /// forgets it.
  void removeMessageHoldOverlay() {
    final entry = _controller.messageHoldOverlayEntry;
    if (entry == null) return;
    _controller.messageHoldOverlayEntry = null;
    _removeAndDisposeOverlayEntry(entry, 'message_overlay_remove_failed');
  }

  void _removeAndDisposeOverlayEntry(OverlayEntry entry, String event) {
    try {
      entry.remove();
    } catch (e, st) {
      // Already removed elsewhere (double close); harmless.
      IsmChatLog.info('Overlay remove failed: $e');
      IsmChatSdkEvents.internal(
        event,
        isError: false,
        error: e,
        stackTrace: st,
      );
    }
    try {
      entry.dispose();
    } catch (_) {
      // Already disposed.
    }
  }

  /// Scrolls to the bottom of the messages list.
  Future<void> scrollDown() async {
    if (!IsmChatUtility.chatPageControllerRegistered) {
      return;
    }
    final scrollController = _controller.messagesScrollController;
    if (scrollController.positions.length != 1) {
      return;
    }
    await scrollController.animateTo(
      0,
      duration: IsmChatConfig.animationDuration,
      curve: Curves.fastOutSlowIn,
    );
  }

  /// Id of the row currently flashed by [flashMessage]; empty when none.
  final RxString _flashedMessageId = ''.obs;
  String get flashedMessageId => _flashedMessageId.value;
  Timer? _messageFlashTimer;

  /// How long a row stays tinted after [scrollToMessageAndFlash].
  static const Duration messageFlashDuration = Duration(milliseconds: 250);

  /// Scrolls to [messageId] and briefly tints its row with the selection
  /// color, e.g. after tapping a reply quote. A media-grid member resolves to
  /// the grid's host row, since only the host is painted.
  Future<void> scrollToMessageAndFlash(String messageId) async {
    if (messageId.isEmpty) return;
    final found = await scrollToMessage(messageId);
    if (!found) return;
    flashMessage(_gridHostIdFor(messageId));
  }

  /// Tints the row of [messageId] for [messageFlashDuration]. A new call
  /// replaces any running flash.
  void flashMessage(String messageId) {
    _messageFlashTimer?.cancel();
    _flashedMessageId.value = messageId;
    _messageFlashTimer = Timer(messageFlashDuration, _clearMessageFlash);
  }

  void _clearMessageFlash() {
    _messageFlashTimer?.cancel();
    _messageFlashTimer = null;
    _flashedMessageId.value = '';
  }

  String _gridHostIdFor(String messageId) {
    final message = _controller.messages
        .firstWhereOrNull((m) => m.messageId == messageId);
    if (message == null || !message.isGridDisplayableMedia) return messageId;
    final group = IsmChatMessageFrameCache.of(_controller.messages)
        .mediaGroupFor(message);
    final host = group.firstWhereOrNull(
      (m) => IsmChatMediaGridGrouping.isGridHost(group, m),
    );
    final hostId = host?.messageId ?? '';
    return hostId.isEmpty ? messageId : hostId;
  }

  /// Scrolls to the message with the specified id.
  ///
  /// Loads older pages (at most [maxOlderPages]) when the message is not in
  /// memory yet. [shouldContinue] lets a caller abandon a long load (e.g. the
  /// user moved to another search match). Returns whether it was found.
  Future<bool> scrollToMessage(
    String messageId, {
    Duration? duration,
    int maxOlderPages = 10,
    bool Function()? shouldContinue,
  }) async {
    if (messageId.isEmpty) {
      return false;
    }

    var index = IsmChatPageViewModel.reversedScrollIndexForMessageId(
      _controller.messages,
      messageId: messageId,
    );
    if (index == null) {
      await _loadOlderMessagesUntilFound(
        messageId,
        maxPages: maxOlderPages,
        shouldContinue: shouldContinue,
      );
      if (shouldContinue != null && !shouldContinue()) return false;
      index = IsmChatPageViewModel.reversedScrollIndexForMessageId(
        _controller.messages,
        messageId: messageId,
      );
    }
    if (index == null) {
      return false;
    }

    await _scrollToMessageIndex(
      index,
      duration: duration ?? IsmChatConfig.animationDuration,
      shouldContinue: shouldContinue,
    );
    return _isScrollTagLaidOut(_controller.messagesScrollController, index);
  }

  /// scroll_to_index reveals a tag via the viewport. After MQTT inserts a row,
  /// keep-alive tags can still be in tagMap while their RenderBox has no size
  /// (NEEDS-LAYOUT) — that is the assertion QA hit. So the row is first
  /// brought into the built range here (only laid-out tags are trusted), and
  /// scroll_to_index only does the final centring.
  Future<void> _scrollToMessageIndex(
    int index, {
    required Duration duration,
    bool Function()? shouldContinue,
  }) async {
    final scrollController = _controller.messagesScrollController;
    if (scrollController.positions.length != 1) {
      return;
    }

    if (!_isScrollTagLaidOut(scrollController, index)) {
      await SchedulerBinding.instance.endOfFrame;
    }

    // Rows off screen are not built. Jump to an estimate from the real row
    // heights, then step a viewport at a time toward the row until it is.
    var usedEstimate = false;
    var stalled = 0;
    for (var step = 0;
        step < _maxRevealSteps && !_isScrollTagLaidOut(scrollController, index);
        step++) {
      if (shouldContinue != null && !shouldContinue()) return;
      if (scrollController.positions.length != 1) return;
      final position = scrollController.position;
      final nearest = _nearestLaidOutIndex(scrollController, index);
      double target;
      if (!usedEstimate || nearest == null) {
        usedEstimate = true;
        target = index * _averageLaidOutRowExtent(scrollController);
      } else {
        // Reverse list: a higher index (older) sits toward maxScrollExtent.
        final direction = index > nearest ? 1.0 : -1.0;
        target = position.pixels + direction * position.viewportDimension * .8;
      }
      target = target
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble();
      if ((target - position.pixels).abs() < 1) {
        // At an edge: a frame lets more rows build (the extent may grow);
        // stop once that no longer helps.
        if (++stalled > 2) break;
        await SchedulerBinding.instance.endOfFrame;
        continue;
      }
      stalled = 0;
      position.jumpTo(target);
      await SchedulerBinding.instance.endOfFrame;
    }

    if (shouldContinue != null && !shouldContinue()) return;
    if (scrollController.positions.length != 1) {
      return;
    }
    if (!_isScrollTagLaidOut(scrollController, index)) {
      IsmChatLog.error('Scroll to message: row $index never came into range');
      return;
    }

    try {
      await scrollController.scrollToIndex(
        index,
        duration: duration,
        preferPosition: AutoScrollPosition.middle,
      );
    } catch (e, st) {
      IsmChatLog.error('Scroll to message failed: $e', st);
    }
  }

  /// Steps of ~0.8 viewport each; enough for long histories once paged in.
  static const int _maxRevealSteps = 120;

  /// Laid-out tag index closest to [index], or null when none is laid out.
  int? _nearestLaidOutIndex(AutoScrollController controller, int index) {
    int? nearest;
    for (final key in controller.tagMap.keys) {
      if (!_isScrollTagLaidOut(controller, key)) continue;
      if (nearest == null || (key - index).abs() < (nearest - index).abs()) {
        nearest = key;
      }
    }
    return nearest;
  }

  /// Mean height of the rows built right now (falls back to
  /// [AutoScrollController.suggestedRowHeight]).
  double _averageLaidOutRowExtent(AutoScrollController controller) {
    var total = 0.0;
    var count = 0;
    for (final key in controller.tagMap.keys) {
      if (!_isScrollTagLaidOut(controller, key)) continue;
      final box = controller.tagMap[key]!.context.findRenderObject()! as RenderBox;
      total += box.size.height;
      count++;
    }
    if (count == 0 || total <= 0) {
      return controller.suggestedRowHeight ?? 72;
    }
    return total / count;
  }

  bool _isScrollTagLaidOut(AutoScrollController controller, int index) {
    final ctx = controller.tagMap[index]?.context;
    if (ctx == null || !ctx.mounted) {
      return false;
    }
    final object = ctx.findRenderObject();
    return object is RenderBox && object.hasSize && object.attached;
  }

  /// Quoted parent / search match may sit above the currently loaded window.
  /// ponytail: bounded by [maxPages] (default 10) — not unbounded.
  Future<void> _loadOlderMessagesUntilFound(
    String messageId, {
    int maxPages = 10,
    bool Function()? shouldContinue,
  }) async {
    for (var page = 0; page < maxPages; page++) {
      if (shouldContinue != null && !shouldContinue()) return;
      if (IsmChatPageViewModel.reversedScrollIndexForMessageId(
            _controller.messages,
            messageId: messageId,
          ) !=
          null) {
        return;
      }
      if (_controller.hasReachedOldestMessage) return;
      for (var wait = 0; wait < 20 && _controller.canCallCurrentApi; wait++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      final before = _controller.messages.length;
      await _controller.getMessagesFromAPI(forPagination: true);
      if (_controller.messages.length <= before) {
        return;
      }
    }
  }
}
