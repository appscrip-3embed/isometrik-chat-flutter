import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

enum _ComposerPanel { none, emoji, attachment }

/// SDK-internal: lets the attachment panel move the shared area with a drag
/// (drag down to close) and learn when it is being closed. Get it with
/// [IsmChatComposerPanelScope.maybeOf]; null outside an
/// [IsmChatComposerPanelSlot].
abstract class IsmChatComposerPanelHandle {
  /// True from the moment the attachment panel is asked to close until it is
  /// gone (its slide-out still shows it).
  ValueListenable<bool> get attachmentClosing;

  /// Distance the panel travels between open and closed.
  double get travel;

  /// Moves the open attachment panel down by [dy] (negative moves it back
  /// up, never past fully open). Returns false, without moving, while the
  /// keyboard is up or the panel is not settled open.
  bool dragBy(double dy);

  /// Ends a [dragBy] drag that does not close the panel: slides back open.
  void settleOpen();
}

/// SDK-internal: provides [IsmChatComposerPanelHandle] to the panels.
class IsmChatComposerPanelScope extends InheritedWidget {
  const IsmChatComposerPanelScope({
    required this.handle,
    required super.child,
    super.key,
  });

  final IsmChatComposerPanelHandle handle;

  static IsmChatComposerPanelHandle? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<IsmChatComposerPanelScope>()
      ?.handle;

  @override
  bool updateShouldNotify(IsmChatComposerPanelScope oldWidget) => false;
}

class _SlotHandle implements IsmChatComposerPanelHandle {
  _SlotHandle(this._state);

  final _IsmChatComposerPanelSlotState _state;

  final ValueNotifier<bool> closing = ValueNotifier(false);

  @override
  ValueListenable<bool> get attachmentClosing => closing;

  @override
  double get travel => math.max(_state._panelHeight - _state._restingExtent, 0);

  @override
  bool dragBy(double dy) => _state._dragBy(dy);

  @override
  void settleOpen() => _state._settleOpen();
}

/// [child] (messages + composer) above one shared bottom area for the
/// keyboard, the emoji board and the attachment panel (WhatsApp style).
///
/// Use it as the body of a Scaffold with `resizeToAvoidBottomInset: false`:
/// this layout makes room for the keyboard itself, so a panel is laid out at
/// full height *behind* the keyboard and swapping them never moves the
/// composer. See [IsmChatComposerPanelSlot] for the sizing rules.
///
/// [child] gets the same [MediaQuery] as in a resizing Scaffold (no bottom
/// `viewInsets`). While a panel shows, its bottom padding is also removed, so
/// a `SafeArea` around any composer (default or host) needs no extra wiring.
class IsmChatComposerPanelLayout extends StatelessWidget {
  const IsmChatComposerPanelLayout({
    required this.showEmoji,
    required this.showAttachments,
    required this.focusNode,
    required this.emojiBoard,
    required this.attachmentBoard,
    required this.child,
    super.key,
  });

  /// See [IsmChatComposerPanelSlot.showEmoji].
  final bool showEmoji;

  /// See [IsmChatComposerPanelSlot.showAttachments].
  final bool showAttachments;

  /// See [IsmChatComposerPanelSlot.focusNode].
  final FocusNode focusNode;

  /// See [IsmChatComposerPanelSlot.emojiBoard].
  final Widget emojiBoard;

  /// See [IsmChatComposerPanelSlot.attachmentBoard].
  final Widget attachmentBoard;

  /// Fills the space above the shared area; its last part is the composer.
  final Widget child;

  @override
  Widget build(BuildContext context) => IsmChatComposerPanelSlot._withContent(
        showEmoji: showEmoji,
        showAttachments: showAttachments,
        focusNode: focusNode,
        emojiBoard: emojiBoard,
        attachmentBoard: attachmentBoard,
        content: child,
      );
}

/// Keyboard-height area below a composer that hosts the emoji board and the
/// attachment panel. Prefer [IsmChatComposerPanelLayout], which also handles
/// the composer's insets.
///
/// Panels take the measured keyboard height
/// ([IsmChatUtility.composerPanelHeight]). The composer's distance from the
/// bottom is the largest of:
///
/// * the keyboard (or the home indicator),
/// * the panel, times how far it has slid in,
/// * the keyboard plus a strip of the panel, while a search field inside the
///   panel (emoji / GIF search) has focus.
///
/// So the keyboard and a panel can trade places, gradually or in one frame,
/// without moving the composer. Space already taken by a resizing Scaffold
/// above is subtracted.
///
/// When a panel closes while [focusNode] has focus, the keyboard is on its
/// way up: the panel stays until the keyboard settles (or ~600 ms pass with
/// no keyboard, e.g. a hardware keyboard).
///
/// Used on its own, the composer above should drop its bottom `SafeArea`
/// while [showEmoji] or [showAttachments] is true.
class IsmChatComposerPanelSlot extends StatefulWidget {
  const IsmChatComposerPanelSlot({
    required this.showEmoji,
    required this.showAttachments,
    required this.focusNode,
    required this.emojiBoard,
    required this.attachmentBoard,
    super.key,
  }) : _content = null;

  const IsmChatComposerPanelSlot._withContent({
    required this.showEmoji,
    required this.showAttachments,
    required this.focusNode,
    required this.emojiBoard,
    required this.attachmentBoard,
    required Widget content,
  }) : _content = content;

  /// Emoji / GIF board requested by the controller.
  final bool showEmoji;

  /// Attachment panel requested by the controller.
  final bool showAttachments;

  /// Composer text field focus; focus while a panel closes means the
  /// keyboard is about to replace it.
  final FocusNode focusNode;

  /// Stays mounted (offstage) so its tab / scroll state survives.
  final Widget emojiBoard;

  /// Built only while it is the visible or closing panel.
  final Widget attachmentBoard;

  /// Set by [IsmChatComposerPanelLayout].
  final Widget? _content;

  @override
  State<IsmChatComposerPanelSlot> createState() =>
      _IsmChatComposerPanelSlotState();
}

class _IsmChatComposerPanelSlotState extends State<IsmChatComposerPanelSlot>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const Duration _slideDuration = Duration(milliseconds: 250);
  static const Curve _slideCurve = Curves.easeOutCubic;

  /// No metric change for this long means the keyboard finished animating.
  static const Duration _settleDelay = Duration(milliseconds: 120);

  /// Collapse a handoff if no soft keyboard shows up (hardware keyboard).
  static const Duration _handoffFallback = Duration(milliseconds: 600);

  /// Room kept for the header and the composer while searching in a panel.
  static const double _searchReservedHeight = 180;

  /// 0: no panel, 1: panel at full height.
  late final AnimationController _presence;

  /// 0..1: how much of the search strip shows above the keyboard.
  late final AnimationController _search;

  /// Panel whose content is on screen; lags [_requested] while closing.
  _ComposerPanel _shown = _ComposerPanel.none;

  /// A panel closed and the keyboard is rising to take its place.
  bool _handoff = false;

  /// A field inside the emoji board (emoji / GIF search) has focus.
  bool _searching = false;
  bool _panelHasFocus = false;

  /// The keyboard is up for [_searching]: fit the panel above it. Set only
  /// once it settles, so the panel does not re-layout during its animation.
  bool _searchSettled = false;

  /// Fixed while a panel shows: a keyboard measured meanwhile applies to the
  /// next opening instead of resizing this one.
  double _panelHeight = 0;

  double _keyboardInset = 0;
  Orientation? _orientation;
  ModalRoute<Object?>? _route;
  Timer? _settleTimer;
  Timer? _handoffTimer;
  late final _SlotHandle _handle = _SlotHandle(this);

  /// False between [deactivate] and [activate]/[dispose]. [mounted] stays
  /// true there, but looking up ancestors through [context] throws.
  bool _active = true;

  /// Safe to read [context] from a timer, observer or future callback.
  bool get _isLive => mounted && _active;

  _ComposerPanel _panelOf(IsmChatComposerPanelSlot w) => w.showEmoji
      ? _ComposerPanel.emoji
      : w.showAttachments
          ? _ComposerPanel.attachment
          : _ComposerPanel.none;

  _ComposerPanel get _requested => _panelOf(widget);

  bool get _hasSoftKeyboard =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.focusNode.addListener(_onComposerFocusChanged);
    _shown = _requested;
    _presence = AnimationController(
      vsync: this,
      duration: _slideDuration,
      value: _shown == _ComposerPanel.none ? 0 : 1,
    )
      ..addListener(_onTick)
      ..addStatusListener(_onAnimationStatus);
    _search = AnimationController(vsync: this, duration: _slideDuration)
      ..addListener(_onTick)
      ..addStatusListener(_onAnimationStatus);
    unawaited(
      IsmChatUtility.restoreKeyboardHeights().then((_) {
        if (_isLive) _refreshHiddenPanelHeight();
      }),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keyboardInset = _readKeyboardInset();
    _route = ModalRoute.of(context);
    final orientation = MediaQuery.orientationOf(context);
    if (orientation != _orientation) {
      _orientation = orientation;
      _panelHeight = IsmChatUtility.composerPanelHeight(context);
    }
  }

  @override
  void didUpdateWidget(IsmChatComposerPanelSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onComposerFocusChanged);
      widget.focusNode.addListener(_onComposerFocusChanged);
    }
    final previous = _panelOf(oldWidget);
    if (previous == _requested) return;
    _handle.closing.value = _shown == _ComposerPanel.attachment &&
        _requested != _ComposerPanel.attachment;
    if (_requested == _ComposerPanel.none) {
      _close();
    } else {
      _open(isSwap: previous != _ComposerPanel.none);
    }
    _updateSearch();
  }

  @override
  void deactivate() {
    _active = false;
    _settleTimer?.cancel();
    _handoffTimer?.cancel();
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _active = true;
    // Reinserted (GlobalKey move): resume the fallback cancelled above.
    if (_handoff) _handoffTimer = Timer(_handoffFallback, _finishHandoff);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.focusNode.removeListener(_onComposerFocusChanged);
    _settleTimer?.cancel();
    _handoffTimer?.cancel();
    _presence.dispose();
    _search.dispose();
    _handle.closing.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- keyboard

  /// Read from the view: a resizing Scaffold above strips `viewInsets` from
  /// [MediaQuery].
  double _readKeyboardInset() {
    final view = View.maybeOf(context);
    if (view == null) return 0;
    return view.viewInsets.bottom / view.devicePixelRatio;
  }

  @override
  void didChangeMetrics() {
    if (!_isLive) return;
    final inset = _readKeyboardInset();
    if (inset != _keyboardInset) setState(() => _keyboardInset = inset);
    _scheduleSettleCheck();
  }

  void _scheduleSettleCheck() {
    _settleTimer?.cancel();
    _settleTimer = Timer(_settleDelay, _onKeyboardSettled);
  }

  void _onKeyboardSettled() {
    if (!_isLive || _readKeyboardInset() <= 0) return;
    // Another screen's keyboard (or the search one) can have another height.
    if (!_panelHasFocus && (_route?.isCurrent ?? true)) {
      IsmChatUtility.recordSettledKeyboardInset(
        _keyboardExtent,
        orientation: MediaQuery.orientationOf(context),
      );
      _refreshHiddenPanelHeight();
    }
    if (_searching && !_searchSettled) setState(() => _searchSettled = true);
    _finishHandoff();
  }

  /// Resizes the hidden panel ahead of time, so opening it costs no layout.
  void _refreshHiddenPanelHeight() {
    if (_shown != _ComposerPanel.none) return;
    final height = IsmChatUtility.composerPanelHeight(context);
    if (height != _panelHeight) setState(() => _panelHeight = height);
  }

  void _onComposerFocusChanged() {
    // Focus went elsewhere (e.g. list drag): no keyboard is coming.
    if (!widget.focusNode.hasFocus) _finishHandoff();
  }

  // --------------------------------------------------------------- panels

  void _open({required bool isSwap}) {
    _cancelHandoff();
    // Emoji <-> attachments: same height, no motion.
    if (!isSwap) {
      final occupied = _occupiedExtent;
      _panelHeight = math.max(
        IsmChatUtility.composerPanelHeight(context),
        _keyboardExtent,
      );
      // Continue from where the composer is: no motion when the keyboard
      // already fills the area, a full slide when nothing does.
      final from = _presenceAt(occupied);
      _presence.value = from;
      if (from < 1) unawaited(_presence.animateTo(1, curve: _slideCurve));
    }
    _shown = _requested;
  }

  void _close() {
    if (_hasSoftKeyboard && widget.focusNode.hasFocus) {
      _handoff = true;
      _handoffTimer?.cancel();
      _handoffTimer = Timer(_handoffFallback, _finishHandoff);
      // Already up (e.g. coming from panel search): no metric change follows.
      if (_keyboardInset > 0) _scheduleSettleCheck();
    } else {
      // A search field in the closed panel must not keep the keyboard up.
      if (_panelHasFocus) IsmChatUtility.hideKeyboard();
      _slideAway();
    }
  }

  void _cancelHandoff() {
    _handoff = false;
    _handoffTimer?.cancel();
    _handoffTimer = null;
  }

  void _finishHandoff() {
    if (!_isLive || !_handoff) return;
    _cancelHandoff();
    _slideAway();
  }

  bool get _isCovered => _panelExtent <= _keyboardExtent + 0.5;

  void _slideAway() {
    if (_search.isDismissed && _isCovered) {
      _removePanel();
      return;
    }
    // With the keyboard staying up, use the whole duration for the part that
    // shows above it; the rest of the panel is already hidden.
    final to = widget.focusNode.hasFocus ? _presenceAt(_keyboardExtent) : 0.0;
    unawaited(
      _presence.animateBack(to, duration: _slideDuration, curve: _slideCurve),
    );
  }

  /// Both animations ended: drop the panel, or keep going if the keyboard
  /// that covered it went away meanwhile.
  void _removeIfClosed() {
    if (!_isLive ||
        _handoff ||
        _shown == _ComposerPanel.none ||
        _requested != _ComposerPanel.none ||
        !_presence.isDismissed ||
        !_search.isDismissed) {
      return;
    }
    _slideAway();
  }

  /// See [IsmChatComposerPanelHandle.dragBy].
  bool _dragBy(double dy) {
    if (_shown != _ComposerPanel.attachment ||
        _requested != _ComposerPanel.attachment ||
        _handoff ||
        _keyboard > 0) {
      return false;
    }
    _presence
      ..stop()
      ..value = _presenceAt(_panelExtent - dy);
    return true;
  }

  /// See [IsmChatComposerPanelHandle.settleOpen].
  void _settleOpen() {
    if (_requested == _ComposerPanel.none || _presence.value >= 1) return;
    unawaited(_presence.animateTo(1, curve: _slideCurve));
  }

  void _removePanel() {
    _handle.closing.value = false;
    setState(() {
      _shown = _ComposerPanel.none;
      _panelHeight = IsmChatUtility.composerPanelHeight(context);
    });
    _presence.value = 0;
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed) _removeIfClosed();
  }

  // --------------------------------------------------------- panel search

  void _onPanelFocusChanged(bool hasFocus) {
    _panelHasFocus = hasFocus;
    _updateSearch();
  }

  void _updateSearch() {
    final searching = _panelHasFocus && _requested == _ComposerPanel.emoji;
    if (searching == _searching) return;
    _searching = searching;
    _searchSettled = false;
    if (searching) {
      unawaited(_search.animateTo(1, curve: _slideCurve));
    } else {
      unawaited(_search.animateBack(0, curve: _slideCurve));
    }
  }

  // --------------------------------------------------------------- sizing
  // Extents are distances from the bottom of the screen.

  double get _ambientInset => MediaQuery.viewInsetsOf(context).bottom;

  double get _keyboard => math.max(_keyboardInset, _ambientInset);

  double get _composerSafe => MediaQuery.paddingOf(context).bottom;

  /// Composer position with no keyboard and no panel. Never above
  /// [_keyboardExtent], also if a host removed only the bottom `padding`.
  double get _restingExtent =>
      math.min(MediaQuery.viewPaddingOf(context).bottom, _keyboardExtent);

  double get _keyboardExtent => _keyboard + _composerSafe;

  double get _panelExtent =>
      lerpDouble(_restingExtent, _panelHeight, _presence.value) ?? 0;

  /// [_presence] value that puts the composer at [extent].
  double _presenceAt(double extent) {
    final rest = _restingExtent;
    final range = _panelHeight - rest;
    if (range <= 0 || extent >= _panelHeight - 0.5) return 1;
    return ((extent - rest) / range).clamp(0.0, 1.0);
  }

  double get _searchStripHeight => math.max(
        math.min(
          IsmChatDimens.twoHundred,
          MediaQuery.sizeOf(context).height - _keyboard - _searchReservedHeight,
        ),
        0,
      );

  double get _occupiedExtent {
    var extent = _keyboardExtent;
    if (_shown != _ComposerPanel.none) extent = math.max(extent, _panelExtent);
    if (_keyboard > 0 && _search.value > 0) {
      extent = math.max(extent, _keyboard + _searchStripHeight * _search.value);
    }
    return extent;
  }

  @override
  Widget build(BuildContext context) {
    final content = widget._content;
    final isShowing = _shown != _ComposerPanel.none;
    final composerPadsSafeArea =
        content == null ? _requested == _ComposerPanel.none : !isShowing;
    final height = _occupiedExtent -
        (composerPadsSafeArea ? _composerSafe : 0) -
        // Already lifted by a resizing Scaffold above.
        (_keyboard - _ambientInset);
    final area = SizedBox(
      width: double.infinity,
      height: math.max(height, 0),
      child: _buildPanels(),
    );
    if (content == null) return area;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _ComposerInsets(
            removeBottomPadding: isShowing,
            child: content,
          ),
        ),
        area,
      ],
    );
  }

  Widget _buildPanels() {
    final aboveKeyboard = _searchSettled && _keyboard > 0;
    final panelHeight = aboveKeyboard
        ? math.max(_searchStripHeight, _panelHeight - _keyboard)
        : _panelHeight;
    // Panels see the same insets with and without the keyboard, so they do
    // not rebuild while it animates.
    final media = MediaQuery.of(context);
    final bottomPadding = aboveKeyboard ? 0.0 : media.viewPadding.bottom;
    return ClipRect(
      // Lay content out at full height and clip, so panels never re-layout
      // while the keyboard animates.
      child: OverflowBox(
        alignment: Alignment.topCenter,
        minHeight: panelHeight,
        maxHeight: panelHeight,
        child: RepaintBoundary(
          child: MediaQuery(
            data: media.copyWith(
              viewInsets: media.viewInsets.copyWith(bottom: 0),
              viewPadding: media.viewPadding.copyWith(bottom: bottomPadding),
              padding: media.padding.copyWith(bottom: bottomPadding),
            ),
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              includeSemantics: false,
              onFocusChange: _onPanelFocusChanged,
              child: IsmChatComposerPanelScope(
                handle: _handle,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Offstage(
                      offstage: _shown != _ComposerPanel.emoji,
                      child: widget.emojiBoard,
                    ),
                    if (_shown == _ComposerPanel.attachment)
                      widget.attachmentBoard,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Gives [child] the insets of a resizing Scaffold body. Always in the tree,
/// so toggling [removeBottomPadding] keeps the text field's state.
class _ComposerInsets extends StatelessWidget {
  const _ComposerInsets({
    required this.removeBottomPadding,
    required this.child,
  });

  final bool removeBottomPadding;
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(
        data: MediaQuery.of(context)
            .removeViewInsets(removeBottom: true)
            .removePadding(removeBottom: removeBottomPadding),
        child: child,
      );
}
