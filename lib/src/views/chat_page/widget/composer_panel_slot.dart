import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

enum _ComposerPanel { none, emoji, attachment }

/// Keyboard-height area below a composer that hosts the emoji board and the
/// attachment panel (WhatsApp style).
///
/// Place it directly below the composer inside a Scaffold with
/// `resizeToAvoidBottomInset: true`. Both panels take the remembered keyboard
/// height ([IsmChatUtility.composerPanelHeight]), so switching between
/// keyboard, emoji and attachments never moves the composer:
///
/// * The reserved height is `panelHeight - keyboardInset - composerSafeArea`.
///   While the keyboard slides down the panel grows by the same amount, and
///   the reverse while it slides up.
/// * When a panel closes and [focusNode] has focus, the keyboard is on its
///   way up: the last panel stays visible and shrinks until the keyboard
///   settles (or ~600 ms pass with no keyboard, e.g. a hardware keyboard).
/// * Opening or closing with no keyboard involved slides the panel.
///
/// The composer above should drop its bottom `SafeArea` while [showEmoji] or
/// [showAttachments] is true; this slot pads the home indicator itself.
class IsmChatComposerPanelSlot extends StatefulWidget {
  const IsmChatComposerPanelSlot({
    required this.showEmoji,
    required this.showAttachments,
    required this.focusNode,
    required this.emojiBoard,
    required this.attachmentBoard,
    super.key,
  });

  /// Emoji / GIF board requested by the controller.
  final bool showEmoji;

  /// Attachment panel requested by the controller.
  final bool showAttachments;

  /// Composer text field focus; focus while a panel closes means the
  /// keyboard is about to replace it.
  final FocusNode focusNode;

  /// Stays mounted (offstage) so its tab / scroll state survives, as before.
  final Widget emojiBoard;

  /// Built only while it is the visible or closing panel.
  final Widget attachmentBoard;

  @override
  State<IsmChatComposerPanelSlot> createState() =>
      _IsmChatComposerPanelSlotState();
}

class _IsmChatComposerPanelSlotState extends State<IsmChatComposerPanelSlot>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const Duration _slideDuration = Duration(milliseconds: 200);

  /// No metric change for this long means the keyboard finished animating.
  static const Duration _settleDelay = Duration(milliseconds: 120);

  /// Collapse a handoff if no soft keyboard shows up (hardware keyboard).
  static const Duration _handoffFallback = Duration(milliseconds: 600);

  late final AnimationController _presence;

  /// Panel whose content is on screen; lags [_requested] while closing.
  _ComposerPanel _shown = _ComposerPanel.none;

  /// A panel closed and the keyboard is rising to take its place.
  bool _handoff = false;

  double _keyboardInset = 0;
  Timer? _settleTimer;
  Timer? _handoffTimer;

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
    _shown = _requested;
    _presence = AnimationController(
      vsync: this,
      duration: _slideDuration,
      value: _shown == _ComposerPanel.none ? 0 : 1,
    )
      ..addListener(_onPresenceTick)
      ..addStatusListener(_onPresenceStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keyboardInset = _readKeyboardInset();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settleTimer?.cancel();
    _handoffTimer?.cancel();
    _presence.dispose();
    super.dispose();
  }

  /// Scaffold strips `viewInsets` from its body's [MediaQuery], so read the
  /// keyboard inset from the view itself.
  double _readKeyboardInset() {
    final view = View.maybeOf(context);
    if (view == null) return 0;
    return view.viewInsets.bottom / view.devicePixelRatio;
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final inset = _readKeyboardInset();
    if (inset != _keyboardInset) {
      // Reserved height only depends on the inset while something shows.
      if (_shown != _ComposerPanel.none || _handoff) {
        setState(() => _keyboardInset = inset);
      } else {
        _keyboardInset = inset;
      }
    }
    _settleTimer?.cancel();
    _settleTimer = Timer(_settleDelay, _onKeyboardSettled);
  }

  void _onKeyboardSettled() {
    if (!mounted) return;
    final inset = _readKeyboardInset();
    if (inset <= 0) return;
    IsmChatUtility.recordSettledKeyboardInset(
      inset + MediaQuery.paddingOf(context).bottom,
    );
    if (_handoff) _finishHandoff(animate: false);
  }

  @override
  void didUpdateWidget(IsmChatComposerPanelSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = _panelOf(oldWidget);
    final requested = _requested;
    if (previous == requested) return;

    if (requested != _ComposerPanel.none) {
      // Open, or swap emoji <-> attachments (same height: no motion).
      _cancelHandoff();
      _shown = requested;
      if (previous != _ComposerPanel.none || _keyboardInset > 0) {
        // The departing keyboard (or the open panel) already covers the area.
        _presence.value = 1;
      } else {
        unawaited(_presence.forward());
      }
      return;
    }

    // Closing.
    if (_hasSoftKeyboard && widget.focusNode.hasFocus) {
      _handoff = true;
      _handoffTimer?.cancel();
      _handoffTimer =
          Timer(_handoffFallback, () => _finishHandoff(animate: true));
    } else if (_keyboardInset > 0) {
      _presence.value = 0;
      _shown = _ComposerPanel.none;
    } else {
      unawaited(_presence.reverse());
    }
  }

  void _cancelHandoff() {
    _handoff = false;
    _handoffTimer?.cancel();
    _handoffTimer = null;
  }

  void _finishHandoff({required bool animate}) {
    if (!mounted || !_handoff) return;
    _cancelHandoff();
    if (_requested != _ComposerPanel.none) return;
    if (animate && _keyboardInset <= 0) {
      // No keyboard came: slide the panel away instead of snapping.
      unawaited(_presence.reverse());
      setState(() {});
      return;
    }
    setState(() {
      _presence.value = 0;
      _shown = _ComposerPanel.none;
    });
  }

  void _onPresenceTick() {
    if (mounted) setState(() {});
  }

  void _onPresenceStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed &&
        _requested == _ComposerPanel.none &&
        !_handoff &&
        mounted) {
      setState(() => _shown = _ComposerPanel.none);
    }
  }

  /// Height kept below the composer, given the keyboard and the composer's
  /// own bottom SafeArea (on only while no panel is requested).
  double _reservedHeight(double target) {
    if (_shown == _ComposerPanel.none && !_handoff) return 0;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final requested = _requested;
    final composerSafe = requested == _ComposerPanel.none ? safeBottom : 0.0;
    final p = _presence.value;
    final double base;
    if (_handoff) {
      base = target;
    } else if (requested != _ComposerPanel.none) {
      // Slide in from the composer's resting SafeArea offset.
      base = lerpDouble(safeBottom, target, p) ?? target;
    } else {
      base = target * p;
    }
    return math.max(base - _keyboardInset - composerSafe, 0);
  }

  @override
  Widget build(BuildContext context) {
    final target = IsmChatUtility.composerPanelHeight(context);
    return SizedBox(
      width: double.infinity,
      height: _reservedHeight(target),
      child: ClipRect(
        // Lay content out at full height and clip, so panels never re-layout
        // while the keyboard animates.
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: target,
          maxHeight: target,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: _shown != _ComposerPanel.emoji,
                child: widget.emojiBoard,
              ),
              if (_shown == _ComposerPanel.attachment) widget.attachmentBoard,
            ],
          ),
        ),
      ),
    );
  }
}
