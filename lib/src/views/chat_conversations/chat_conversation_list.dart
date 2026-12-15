import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';

/// `ChatConversationList` can be used to show the list of all the conversations user has done.
class IsmChatConversationList extends StatelessWidget {
  const IsmChatConversationList({
    super.key,
  });

  /// Pull-to-refresh returns at once, so the list springs back without a
  /// loader; the sync runs in the background and rows update in place when
  /// it lands. Awaiting it here held the pulled list (and the spinner) until
  /// the API, the database writes and the list reload had all finished.
  Future<void> _onRefresh() async {
    if (!IsmChatUtility.conversationControllerRegistered) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(_refreshInBackground());
  }

  /// The background refresh that is running now. Pulling again while it runs
  /// joins it instead of firing another round of requests.
  static Future<void>? _backgroundRefresh;

  static Future<void> _refreshInBackground() =>
      _backgroundRefresh ??= _runBackgroundRefresh()
          .whenComplete(() => _backgroundRefresh = null);

  /// Never throws: it runs unawaited.
  static Future<void> _runBackgroundRefresh() async {
    try {
      if (!IsmChatUtility.conversationControllerRegistered) {
        return;
      }
      final controller = IsmChatUtility.conversationController;
      controller.searchConversationTEC.clear();
      unawaited(IsmChat.i.getStorageUsage(forceRefresh: true));
      // Independent calls: run them side by side.
      await Future.wait<void>([
        controller.getChatConversations(origin: ApiCallOrigin.referesh),
        if (Get.isRegistered<IsmChatMqttController>())
          Get.find<IsmChatMqttController>().getChatConversationsUnreadCount(),
      ]);
    } catch (e, st) {
      IsmChatLog.error('Chat list pull-to-refresh failed: $e', st);
    }
  }

  Future<bool> _onLoading() async {
    if (!IsmChatUtility.conversationControllerRegistered) {
      return true;
    }
    final controller = IsmChatUtility.conversationController;
    final chats = await controller.getChatConversations(
      skip: controller.conversations.length.pagination(),
      origin: ApiCallOrigin.loadMore,
    );
    return chats.isEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = IsmChatProperties.conversationProperties.height;

    final listBody = kIsWeb
        ? _ConversationPullRefresh(
            onRefresh: _onRefresh,
            onLoading: _onLoading,
            enablePullToRefresh: false,
          )
        : SlidableAutoCloseBehavior(
            child: _ConversationPullRefresh(
              onRefresh: _onRefresh,
              onLoading: _onLoading,
              enablePullToRefresh: true,
            ),
          );

    final body = maxHeight != null
        ? SizedBox(height: maxHeight, child: listBody)
        : listBody;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const IsmChatStorageQuotaListBanner(),
        Expanded(child: body),
      ],
    );
  }
}

/// One stable [ListView] under [SmartRefresher] so [conversationScrollController]
/// is not re-bound after pull-to-refresh (GetX used to rebuild a new list).
class _ConversationPullRefresh extends StatefulWidget {
  const _ConversationPullRefresh({
    required this.onRefresh,
    required this.onLoading,
    required this.enablePullToRefresh,
  });

  final Future<void> Function() onRefresh;
  final Future<bool> Function() onLoading;
  final bool enablePullToRefresh;

  @override
  State<_ConversationPullRefresh> createState() =>
      _ConversationPullRefreshState();
}

class _ConversationPullRefreshState extends State<_ConversationPullRefresh> {
  static const _listKey = PageStorageKey<String>('ism_chat_conversation_list');

  /// Furthest the list can be pulled down past its top.
  static const double _maxPull = 40;

  /// Pull distance that fires the refresh on release.
  static const double _triggerPull = 32;

  late final IsmChatConversationsController _controller;
  Worker? _conversationsWorker;
  Worker? _loadingWorker;

  void _scheduleRebuild() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _controller = IsmChatUtility.conversationController;
    // List data changes (MQTT, refresh, search).
    _conversationsWorker = ever<List<IsmChatConversationModel>>(
      _controller.conversations as RxInterface<List<IsmChatConversationModel>>,
      (_) => _scheduleRebuild(),
    );
    // Empty inbox: load finishes by clearing the flag only — conversations
    // stays [] so the worker above never fires; without this, loader sticks.
    _loadingWorker = ever<bool>(
      _controller.isConversationsLoadingRx,
      (_) => _scheduleRebuild(),
    );
  }

  @override
  void dispose() {
    _conversationsWorker?.dispose();
    _loadingWorker?.dispose();
    super.dispose();
  }

  int _itemCount(List<IsmChatConversationModel> items) =>
      items.isNotEmpty ? items.length : 1;

  double _placeholderExtent(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    return screenHeight * 0.45;
  }

  Widget _emptyChild() {
    final isSearching = _controller.isSearchingConversations;
    if (isSearching) {
      return IsmChatProperties.conversationProperties.searchPlaceholder ??
          IsmChatEmptyView(
            icon: Icon(
              Icons.search_off_outlined,
              size: IsmChatDimens.fifty,
              color: IsmChatColors.greyColor,
            ),
            text: IsmChatStrings.noResultsFound,
          );
    }
    return IsmChatProperties.conversationProperties.placeholder ??
        IsmChatEmptyView(
          icon: Icon(Icons.chat_outlined),
          text: IsmChatStrings.noConversation,
        );
  }

  Widget _placeholderTile(BuildContext context) {
    final content = _controller.isConversationsLoading
        ? const IsmChatLoadingDialog()
        : _emptyChild();
    return SizedBox(
      height: _placeholderExtent(context),
      child: Center(child: content),
    );
  }

  Widget _conversationTile(
    BuildContext context,
    List<IsmChatConversationModel> items,
    int index,
  ) {
    final conversation = items[index];
    return IsmChatTapHandler(
      // Stable identity: when a chat moves to the top its row keeps its
      // element and state instead of being matched by index.
      key: ValueKey<String>(conversation.conversationId ?? 'index-$index'),
      onTap: () async {
        IsmChatProperties.conversationProperties.onChatTap
            ?.call(context, conversation);
        if (IsmChatProperties.conversationProperties.shouldGoToChatPage
                ?.call(context, conversation) ??
            true) {
          await _controller.updateLocalConversation(conversation);
          await _controller.goToChatPage();
        }
      },
      child: IsmChatProperties.conversationProperties.cardBuilder
              ?.call(context, conversation, index) ??
          _SlidableWidget(conversation: conversation),
    );
  }

  Widget _listView() {
    // `userConversations` filters into a new list on every read; it was read
    // for every tile and separator (quadratic per rebuild).
    final items = _controller.userConversations;
    final showingPlaceholder = items.isEmpty;
    final indexById = <String, int>{
      for (var i = 0; i < items.length; i++)
        if ((items[i].conversationId ?? '').isNotEmpty)
          items[i].conversationId!: i,
    };
    return ListView.separated(
      key: _listKey,
      padding: IsmChatDimens.edgeInsets0_10,
      itemCount: _itemCount(items),
      // Separated lists interleave separators, so item i is child 2 * i.
      // (findItemIndexCallback replaces this in newer Flutter, but host apps
      // on older Flutter versions do not have it.)
      // ignore: deprecated_member_use
      findChildIndexCallback: (key) {
        final item = key is ValueKey<String> ? indexById[key.value] : null;
        return item == null ? null : item * 2;
      },
      controller: _controller.conversationScrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      separatorBuilder: (context, index) {
        if (showingPlaceholder) return const SizedBox.shrink();
        return IsmChatProperties.conversationProperties.conversationDivider ??
            IsmChatDimens.boxHeight2;
      },
      addAutomaticKeepAlives: true,
      itemBuilder: (context, index) {
        if (showingPlaceholder) {
          return _placeholderTile(context);
        }
        return _conversationTile(context, items, index);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _listView();

    if (!widget.enablePullToRefresh) {
      return list;
    }

    return RefreshConfiguration(
      enableScrollWhenRefreshCompleted: true,
      // Don't reserve footer space when the list is shorter than the screen.
      hideFooterWhenNotFull: true,
      // SmartRefresher treats AlwaysScrollableScrollPhysics as "bouncing" on
      // iOS/macOS and then allows unlimited overscroll at both ends, so rows
      // could be dragged/flung off screen on top of clamping physics. Pin the
      // limits to its non-bouncing values so every platform clamps alike:
      // header pull is capped, no overscroll past the bottom, flings stop at
      // the edges.
      //
      // A short pull: the list stretches at most [_maxPull] and the refresh
      // fires past [_triggerPull]. The trigger must stay below the cap or it
      // can never be reached (the package default trigger is 80).
      maxOverScrollExtent: _maxPull,
      headerTriggerDistance: _triggerPull,
      maxUnderScrollExtent: 0,
      topHitBoundary: 0,
      bottomHitBoundary: 0,
      child: IsmChatPullToRefresh(
        // The refresh runs in the background ([IsmChatConversationList
        // ._onRefresh] returns at once), so there is nothing to wait on: no
        // spinner and no gap held above the list. A host refreshHeader still
        // shows while pulling.
        header: RefreshHeader(
          holdSpaceWhileRefreshing: false,
          showIndicator:
              IsmChatProperties.conversationProperties.refreshHeader != null,
        ),
        footer: const RefreshFooter(),
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        onRefresh: widget.onRefresh,
        onLoading: widget.onLoading,
        child: list,
      ),
    );
  }
}

class _SlidableWidget extends StatefulWidget {
  const _SlidableWidget({required this.conversation});

  final IsmChatConversationModel conversation;

  @override
  State<_SlidableWidget> createState() => _SlidableWidgetState();
}

class _SlidableWidgetState extends State<_SlidableWidget>
    with SingleTickerProviderStateMixin {
  SlidableController? slidableController;

  final controller = IsmChatUtility.conversationController;

  /// Typing label for this conversation ('' when nobody types). Kept in
  /// state so a typing event elsewhere does not rebuild this card: the card's
  /// Obx used to read the shared typing list, rebuilding every tile.
  String _typingLabel = '';
  Worker? _typingWorker;

  @override
  void initState() {
    slidableController = SlidableController(this);
    super.initState();
    _typingLabel = _readTypingLabel();
    if (Get.isRegistered<IsmChatMqttController>()) {
      final typingUsers = Get.find<IsmChatMqttController>().typingUsers;
      _typingWorker = ever<List<IsmChatTypingModel>>(
        typingUsers as RxInterface<List<IsmChatTypingModel>>,
        (_) => _refreshTyping(),
      );
    }
  }

  @override
  void didUpdateWidget(covariant _SlidableWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation.conversationId !=
        widget.conversation.conversationId) {
      _typingLabel = _readTypingLabel();
    }
  }

  @override
  void dispose() {
    _typingWorker?.dispose();
    slidableController?.dispose();
    super.dispose();
  }

  String _readTypingLabel() {
    try {
      return widget.conversation.isSomeoneTyping
          ? widget.conversation.typingUsers
          : '';
    } catch (_) {
      return '';
    }
  }

  void _refreshTyping() {
    final next = _readTypingLabel();
    if (next != _typingLabel && mounted) {
      setState(() => _typingLabel = next);
    }
  }

  /// Swipe-right actions: the host's own, then Pin / Unpin.
  ///
  /// Host [IsmChatConversationProperties.actions] keep their own opt-in rules.
  /// [IsmChatFeature.pinConversation] is enough to show Pin, unless the host's
  /// `isSlidableEnable` or `startActionSlidableEnable` turns this row off.
  ActionPane? _startActionPane(
    BuildContext context, {
    required bool hostSlidable,
  }) {
    final properties = IsmChatProperties.conversationProperties;
    final startEnabled = properties.startActionSlidableEnable
        ?.call(context, widget.conversation);
    final hostActions = hostSlidable && (startEnabled ?? false)
        ? properties.actions ?? const <IsmChatConversationAction>[]
        : const <IsmChatConversationAction>[];
    final showPin = IsmChatConversationPinCoordinator.isEnabled &&
        (widget.conversation.conversationId ?? '').isNotEmpty &&
        (hostSlidable || properties.isSlidableEnable == null) &&
        (startEnabled ?? true);

    if (hostActions.isEmpty && !showPin) return null;
    return ActionPane(
      extentRatio: !showPin
          ? 0.3
          : hostActions.isEmpty
              ? 0.25
              : 0.5,
      motion: const ScrollMotion(),
      children: [
        ...hostActions.map(
          (e) => IsmChatActionWidget(
            onTap: () {
              slidableController?.close();
              e.onTap.call(widget.conversation);
            },
            decoration: e.decoration,
            icon: e.icon,
            label: e.label,
            labelStyle: e.labelStyle,
          ),
        ),
        if (showPin) _pinAction(),
      ],
    );
  }

  Widget _pinAction() {
    final theme = IsmChatConfig.chatTheme.chatListCardThemData;
    final isPinned = widget.conversation.isPinned == true;
    return SlidableAction(
      onPressed: (_) => unawaited(
        controller.updateConversationPin(
          conversationId: widget.conversation.conversationId ?? '',
          isPinned: !isPinned,
        ),
      ),
      backgroundColor: theme?.pinActionBackgroundColor ??
          IsmChatConfig.chatTheme.primaryColor ??
          IsmChatColors.primaryColorLight,
      foregroundColor: theme?.pinActionForegroundColor,
      icon: isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
      label: isPinned ? IsmChatStrings.unpin : IsmChatStrings.pin,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hostSlidable = IsmChatProperties
            .conversationProperties.isSlidableEnable
            ?.call(context, widget.conversation) ??
        false;
    return _slidable(
      context,
      hostSlidable: hostSlidable,
      startActionPane: _startActionPane(context, hostSlidable: hostSlidable),
    );
  }

  Widget _slidable(
    BuildContext context, {
    required bool hostSlidable,
    required ActionPane? startActionPane,
  }) =>
      Slidable(
        controller: slidableController,
        direction: Axis.horizontal,
        enabled: hostSlidable || startActionPane != null,
        startActionPane: startActionPane,
        // Pin can enable swiping by itself; that must not expose Delete or
        // host end actions where the host never enabled swiping.
        endActionPane: !hostSlidable ||
                (!IsmChatProperties.conversationProperties.allowDelete &&
                    !(IsmChatProperties
                            .conversationProperties.endActionSlidableEnable
                            ?.call(context, widget.conversation) ??
                        true))
            ? null
            : !IsmChatProperties.conversationProperties.allowDelete &&
                    (IsmChatProperties.conversationProperties.endActions ==
                            null ||
                        IsmChatProperties
                                .conversationProperties.endActions?.isEmpty ==
                            true)
                ? null
                : ActionPane(
                    extentRatio: 0.3,
                    motion: const StretchMotion(),
                    children: [
                      ...IsmChatProperties.conversationProperties.endActions
                              ?.map(
                            (e) => IsmChatActionWidget(
                              onTap: () {
                                slidableController?.close();
                                e.onTap.call(widget.conversation);
                              },
                              decoration: e.decoration,
                              icon: e.icon,
                              label: e.label,
                              labelStyle: e.labelStyle,
                            ),
                          ) ??
                          [],
                      if (IsmChatProperties.conversationProperties.allowDelete)
                        SlidableAction(
                          onPressed: (_) async {
                            await IsmChatContextWidget.showBottomsheetContext(
                              content: IsmChatClearConversationBottomSheet(
                                widget.conversation,
                              ),
                              backgroundColor: IsmChatColors.transparent,
                              isDismissible: true,
                              elevation: 0,
                            );
                          },
                          flex: 1,
                          backgroundColor: IsmChatColors.redColor,
                          foregroundColor: IsmChatColors.whiteColor,
                          icon: Icon(
                            widget.conversation.isGroup == true
                                ? Icons.logout_rounded
                                : Icons.delete_rounded,
                            color: IsmChatColors.whiteColor,
                          ).icon,
                          label: widget.conversation.isGroup == true
                              ? IsmChatStrings.exitGroup
                              : IsmChatStrings.delete,
                        ),
                    ],
                  ),
        // Always read an Rx inside Obx. A web-only ternary short-circuits on
        // mobile and GetX throws "improper use of a GetX" (no listeners).
        child: Obx(
          () {
            final isSelected = controller.currentConversationId ==
                widget.conversation.conversationId;
            return IsmChatConversationCard(
              canShowStack: IsmChatProperties
                  .conversationProperties.cardElementBuilders?.canShowStack,
              onProfileTap: IsmChatProperties
                  .conversationProperties.cardElementBuilders?.onProfileTap,
              isShowBackgroundColor:
                  IsmChatResponsive.isWeb(context) ? isSelected : false,
              name: IsmChatProperties
                  .conversationProperties.cardElementBuilders?.name,
              nameBuilder: IsmChatProperties
                  .conversationProperties.cardElementBuilders?.nameBuilder,
              trailing: IsmChatProperties
                  .conversationProperties.cardElementBuilders?.trailing,
              trailingBuilder: IsmChatProperties
                  .conversationProperties.cardElementBuilders?.trailingBuilder,
              profileImageUrl: IsmChatProperties
                  .conversationProperties.cardElementBuilders?.profileImageUrl,
              subtitle: IsmChatProperties
                  .conversationProperties.cardElementBuilders?.subtitle,
              widget.conversation,
              profileImageBuilder: IsmChatProperties.conversationProperties
                  .cardElementBuilders?.profileImageBuilder,
              subtitleBuilder: _typingLabel.isEmpty
                  ? IsmChatProperties.conversationProperties
                      .cardElementBuilders?.subtitleBuilder
                  : (_, __, ___) => Text(
                        _typingLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: IsmChatStyles.typing,
                      ),
              onTap: () async {
                if (IsmChatProperties.conversationProperties.onChatTap !=
                    null) {
                  IsmChatProperties.conversationProperties.onChatTap?.call(
                    context,
                    widget.conversation,
                  );
                }
                if (IsmChatProperties.conversationProperties.shouldGoToChatPage
                        ?.call(context, widget.conversation) ??
                    true) {
                  await controller
                      .updateLocalConversation(widget.conversation);

                  await controller.goToChatPage();
                }
              },
              onLongPress: () {
                if (IsmChatProperties.conversationProperties.onLongPress !=
                    null) {
                  IsmChatProperties.conversationProperties.onLongPress?.call(
                    context,
                    widget.conversation,
                  );
                }
              },
            );
          },
        ),
      );
}
