import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Pull-to-refresh and load-more for a list, on Flutter's [RefreshIndicator].
///
/// - Pulling down past the top calls [onRefresh].
/// - Scrolling to within [loadMoreExtent] of the end calls [onLoading], one
///   call at a time. It returns `true` when there is nothing more, which
///   stops further calls until the next refresh. After a failed load, the
///   next drag tries again.
/// - Put a [RefreshFooter] as the list's last item to show the next page
///   loading.
///
/// [child] should be the scroll view itself ([ScrollView] or
/// [SingleChildScrollView]), with always-scrollable physics so a short list
/// can still be pulled. Anything else, such as an empty state, is made
/// scrollable at the viewport's height.
///
/// Each instance keeps its own state, so the same screen can be shown in
/// several tabs or routes at once.
class IsmChatPullToRefresh extends StatefulWidget {
  const IsmChatPullToRefresh({
    super.key,
    required this.child,
    this.onRefresh,
    this.onLoading,
    this.enablePullDown = true,
    this.enablePullUp = true,
    this.header,
    this.footer,
    this.physics = const ClampingScrollPhysics(),
    this.loadMoreExtent = 200,
  });

  /// The list.
  final Widget child;

  /// Reloads the list.
  final Future<void> Function()? onRefresh;

  /// Loads the next page. Returns `true` when the server has no more items.
  final Future<bool> Function()? onLoading;

  /// Whether pulling down refreshes.
  final bool enablePullDown;

  /// Whether reaching the end loads more.
  final bool enablePullUp;

  /// Shown at the top while refreshing, in place of the platform spinner.
  /// Defaults to [IsmChatConversationProperties.refreshHeader] when that is
  /// set.
  final Widget? header;

  /// What [RefreshFooter] shows while the next page loads.
  final Widget? footer;

  /// Physics for a [child] that is not a [ScrollView].
  final ScrollPhysics physics;

  /// How close to the end, in pixels, the next page starts loading.
  final double loadMoreExtent;

  @override
  State<IsmChatPullToRefresh> createState() => _IsmChatPullToRefreshState();
}

enum _LoadMore { idle, loading, failed, noMore }

class _IsmChatPullToRefreshState extends State<IsmChatPullToRefresh> {
  /// What [RefreshFooter] shows. Mirrors [_state], but is only changed
  /// outside of layout.
  final _footer = ValueNotifier<_LoadMore>(_LoadMore.idle);

  /// Whether a custom [IsmChatPullToRefresh.header] is showing.
  final _header = ValueNotifier<bool>(false);

  _LoadMore _state = _LoadMore.idle;
  bool _refreshing = false;
  bool _draggedSinceFailure = false;

  @override
  void dispose() {
    _footer.dispose();
    _header.dispose();
    super.dispose();
  }

  void _setState(_LoadMore state) {
    _state = state;
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      // Scroll notifications can arrive during layout; rebuilding the footer
      // from there is not allowed.
      scheduler.addPostFrameCallback((_) {
        if (mounted) _footer.value = _state;
      });
    } else {
      _footer.value = state;
    }
  }

  Future<void> _onRefresh() async {
    _refreshing = true;
    try {
      await widget.onRefresh?.call();
      // A fresh first page: there may be more again.
      if (mounted && _state != _LoadMore.loading) _setState(_LoadMore.idle);
    } catch (e, st) {
      IsmChatLog.error('Pull to refresh failed: $e', st);
    } finally {
      _refreshing = false;
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _draggedSinceFailure = true;
    }
    // Only while moving toward the end: scrolling back up from it must not
    // ask for another page.
    final towardEnd = switch (notification) {
      ScrollUpdateNotification(:final scrollDelta) => (scrollDelta ?? 0) > 0,
      OverscrollNotification(:final overscroll) => overscroll > 0,
      _ => false,
    };
    if (towardEnd) _maybeLoadMore(notification.metrics);
    return false;
  }

  void _maybeLoadMore(ScrollMetrics metrics) {
    if (!widget.enablePullUp || widget.onLoading == null || _refreshing) {
      return;
    }
    switch (_state) {
      case _LoadMore.loading:
      case _LoadMore.noMore:
        return;
      case _LoadMore.failed:
        if (!_draggedSinceFailure) return;
      case _LoadMore.idle:
        break;
    }
    // A list that fits on screen has no end to reach.
    if (metrics.maxScrollExtent <= 0 ||
        metrics.extentAfter > widget.loadMoreExtent) {
      return;
    }
    unawaited(_loadMore());
  }

  Future<void> _loadMore() async {
    _setState(_LoadMore.loading);
    _draggedSinceFailure = false;
    try {
      final noMore = await widget.onLoading!.call();
      if (mounted) _setState(noMore ? _LoadMore.noMore : _LoadMore.idle);
    } catch (e, st) {
      IsmChatLog.error('Loading more failed: $e', st);
      if (mounted) _setState(_LoadMore.failed);
    }
  }

  void _onHeaderStatus(RefreshIndicatorStatus? status) {
    _header.value =
        status == RefreshIndicatorStatus.armed ||
        status == RefreshIndicatorStatus.snap ||
        status == RefreshIndicatorStatus.refresh;
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    var list = child is ScrollView || child is SingleChildScrollView
        ? child
        : LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              physics: AlwaysScrollableScrollPhysics(parent: widget.physics),
              child: SizedBox(height: constraints.maxHeight, child: child),
            ),
          );
    list = _LoadMoreScope(
      notifier: _footer,
      footer: widget.footer,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: list,
      ),
    );
    if (!widget.enablePullDown || widget.onRefresh == null) return list;

    final header =
        widget.header ?? IsmChatProperties.conversationProperties.refreshHeader;
    if (header == null) {
      return RefreshIndicator.adaptive(
        onRefresh: _onRefresh,
        color: IsmChatConfig.chatTheme.primaryColor,
        child: list,
      );
    }
    return Stack(
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: _onRefresh,
          onStatusChange: _onHeaderStatus,
          child: list,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: ValueListenableBuilder<bool>(
              valueListenable: _header,
              builder: (_, show, _) => show ? header : const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );
  }
}

/// Hands the load-more state down to the [RefreshFooter] in the list.
class _LoadMoreScope extends InheritedNotifier<ValueNotifier<_LoadMore>> {
  const _LoadMoreScope({
    required super.notifier,
    required this.footer,
    required super.child,
  });

  final Widget? footer;

  @override
  bool updateShouldNotify(_LoadMoreScope oldWidget) =>
      super.updateShouldNotify(oldWidget) || footer != oldWidget.footer;
}

/// Height of [RefreshHeader] and [RefreshFooter]. The footer keeps it in
/// every state, so the list does not shift when the spinner appears.
const double _kIndicatorHeight = 60;

/// A spinner, or [IsmChatConversationProperties.refreshHeader] when set.
/// Pass it as [IsmChatPullToRefresh.header] to show it in place of the
/// platform's pull-to-refresh spinner.
class RefreshHeader extends StatelessWidget {
  const RefreshHeader({
    super.key,
    this.holdSpaceWhileRefreshing = true,
    this.showIndicator = true,
  });

  /// Whether the spinner (or the host's
  /// [IsmChatConversationProperties.refreshHeader]) is drawn at all.
  ///
  /// When `false` the pull still fires the refresh, but nothing is painted
  /// above the first row. Use it when the refresh runs in the background and
  /// the call site returns at once.
  final bool showIndicator;

  /// Kept for source compatibility; has no effect. [IsmChatPullToRefresh]
  /// draws the header over the list, so it never reserves layout space.
  final bool holdSpaceWhileRefreshing;

  @override
  Widget build(BuildContext context) =>
      showIndicator ? const _LoadingBox() : const SizedBox.shrink();
}

/// The last item of a list inside [IsmChatPullToRefresh]: a spinner while
/// the next page loads, [IsmChatConversationProperties.refreshFooter] once
/// there is nothing more, and empty space otherwise.
class RefreshFooter extends StatelessWidget {
  const RefreshFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_LoadMoreScope>();
    return switch (scope?.notifier?.value ?? _LoadMore.idle) {
      _LoadMore.loading => scope?.footer ?? const _LoadingBox(),
      _LoadMore.noMore =>
        IsmChatProperties.conversationProperties.refreshFooter ??
            const SizedBox(height: _kIndicatorHeight),
      _LoadMore.idle ||
      _LoadMore.failed => const SizedBox(height: _kIndicatorHeight),
    };
  }
}

class _LoadingBox extends StatelessWidget {
  const _LoadingBox();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _kIndicatorHeight,
    child: Center(
      child:
          IsmChatProperties.conversationProperties.refreshHeader ??
          SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator.adaptive(
              strokeWidth: 2.5,
              backgroundColor: IsmChatConfig.chatTheme.primaryColor,
            ),
          ),
    ),
  );
}
