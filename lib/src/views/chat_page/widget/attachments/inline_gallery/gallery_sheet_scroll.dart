import 'dart:math' as math;

import 'package:flutter/gestures.dart' show Drag, DragStartDetails;
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/composer_panel_slot.dart'
    show IsmChatComposerPanelHandle;

/// Finger speed (px/s) above which a release follows the fling direction.
const double kIsmGalleryFlingVelocity = 700;

/// Where the gallery sheet rests after a drag: true = fully open, false =
/// the strip under the tiles.
///
/// [velocity] is the finger's vertical speed in px/s (positive = down).
/// A fast fling goes its way. Otherwise a drag that started at the strip
/// opens past 25 % of the travel and one that started open stays open above
/// 75 %, so small accidental moves never flip the state.
@visibleForTesting
bool resolveGallerySnap({
  required double extent,
  required double maxExtent,
  required double velocity,
  required bool startedOpen,
}) {
  if (maxExtent <= 0) return false;
  if (velocity.abs() > kIsmGalleryFlingVelocity) return velocity < 0;
  final fraction = (extent / maxExtent).clamp(0.0, 1.0);
  return startedOpen ? fraction > 0.75 : fraction > 0.25;
}

/// Moves the gallery sheet (and, for a drag that starts at the strip, the
/// whole attachment panel) with the finger, and settles it with a spring.
///
/// Every drag source feeds it: the tiles and handle, the sheet header, and
/// the gallery scroll views through [IsmGallerySheetScrollController].
class IsmGallerySheetDriver {
  IsmGallerySheetDriver({
    required TickerProvider vsync,
    required this.onClosePanel,
  }) : extent = AnimationController.unbounded(vsync: vsync);

  /// Sheet lift above the strip, in px: 0 at the strip, [maxExtent] open.
  final AnimationController extent;

  /// Closes the whole attachment panel (drag down from the strip).
  final VoidCallback onClosePanel;

  /// Lift at which the sheet's top reaches the top of the screen. 0 when
  /// there is no gallery (the driver then only closes the panel).
  double maxExtent = 0;

  /// The slot hosting the panel; null when used outside one.
  IsmChatComposerPanelHandle? panel;

  /// False while the keyboard is up (no expanding then).
  bool canExpand = true;

  /// Called first in [begin] (re-measure geometry).
  VoidCallback? onBegin;

  static final SpringDescription _spring =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 500);

  bool _startedOpen = false;
  bool _startedAtStrip = false;
  bool _moved = false;
  double _panelDrag = 0;

  /// Expansion progress, 0..1.
  double get progress =>
      maxExtent <= 0 ? 0 : (extent.value / maxExtent).clamp(0.0, 1.0);

  /// [progress] as an animation, for fades that should not rebuild.
  late final Animation<double> openness = _Openness(this);

  bool get isOpen => maxExtent > 0 && extent.value >= maxExtent - 0.5;

  bool get isAtStrip => extent.value <= 0.5;

  /// Moving toward or resting in the open state.
  bool get isExpandedOrExpanding =>
      extent.value > 0.5 &&
      (!extent.isAnimating || _target == _SheetTarget.open);

  _SheetTarget? _target;

  /// A drag starts: stops any settle animation.
  void begin() {
    onBegin?.call();
    extent.stop();
    _target = null;
    _startedOpen = isOpen;
    _startedAtStrip = isAtStrip;
    _moved = false;
    _panelDrag = 0;
  }

  /// Applies a finger move of [dy] px (positive = down). Returns the part
  /// the sheet and panel did not use.
  double drag(double dy) {
    if (dy == 0) return 0;
    _moved = true;
    if (dy > 0) {
      final current = extent.value;
      if (current > 0) {
        final used = math.min(dy, current);
        extent.value = current - used;
        dy -= used;
        if (dy <= 0) return 0;
      }
      final panel = this.panel;
      if (_startedAtStrip && panel != null && panel.dragBy(dy)) {
        _panelDrag += dy;
        return 0;
      }
      return dy;
    }
    if (_panelDrag > 0) {
      final used = math.min(-dy, _panelDrag);
      panel?.dragBy(-used);
      _panelDrag -= used;
      dy += used;
      if (dy >= 0) return 0;
    }
    if (!canExpand || maxExtent <= 0) return dy;
    final room = maxExtent - extent.value;
    if (room <= 0) return dy;
    final used = math.min(-dy, room);
    extent.value += used;
    return dy + used;
  }

  /// The finger lifts with [velocity] px/s (positive = down).
  void end(double velocity) {
    if (_panelDrag > 0) {
      final travel = panel?.travel ?? 0;
      _panelDrag > travel * 0.3 || velocity > kIsmGalleryFlingVelocity
          ? onClosePanel()
          : panel?.settleOpen();
      _panelDrag = 0;
      return;
    }
    if (!_moved) return;
    final open = resolveGallerySnap(
      extent: extent.value,
      maxExtent: maxExtent,
      velocity: velocity,
      startedOpen: _startedOpen,
    );
    settle(open: open, velocity: velocity);
  }

  /// Springs to open or to the strip. [velocity] is the finger's (px/s,
  /// positive = down).
  void settle({required bool open, double velocity = 0}) {
    final target = open ? maxExtent : 0.0;
    _target = open ? _SheetTarget.open : _SheetTarget.strip;
    if ((extent.value - target).abs() < 0.5) {
      extent.value = target;
      return;
    }
    extent.animateWith(
      _ClampedSpring(
        SpringSimulation(_spring, extent.value, target, -velocity),
        target,
        maxExtent,
      ),
    );
  }

  /// Back to the strip.
  void collapse() => settle(open: false);

  void dispose() => extent.dispose();
}

enum _SheetTarget { open, strip }

class _Openness extends Animation<double>
    with AnimationWithParentMixin<double> {
  _Openness(this._driver);

  final IsmGallerySheetDriver _driver;

  @override
  Animation<double> get parent => _driver.extent;

  @override
  double get value => _driver.progress;
}

/// Keeps a spring inside 0..max and lands exactly on its target.
class _ClampedSpring extends Simulation {
  _ClampedSpring(this._spring, this._target, this._max);

  final SpringSimulation _spring;
  final double _target;
  final double _max;

  @override
  double x(double time) =>
      isDone(time) ? _target : _spring.x(time).clamp(0.0, math.max(_max, 0.0));

  @override
  double dx(double time) => _spring.dx(time);

  @override
  bool isDone(double time) => _spring.isDone(time);
}

/// Scroll controller for the gallery lists: drags first move the sheet
/// (up until it is open, down while the list is at its top), the rest
/// scrolls. Same idea as [DraggableScrollableSheet].
class IsmGallerySheetScrollController extends ScrollController {
  IsmGallerySheetScrollController(this.driver);

  final IsmGallerySheetDriver driver;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) =>
      _GallerySheetScrollPosition(
        driver: driver,
        physics: physics,
        context: context,
        oldPosition: oldPosition,
      );
}

class _GallerySheetScrollPosition extends ScrollPositionWithSingleContext {
  _GallerySheetScrollPosition({
    required this.driver,
    required super.physics,
    required super.context,
    super.oldPosition,
  });

  final IsmGallerySheetDriver driver;

  /// This gesture moved the sheet or the panel.
  bool _drove = false;

  bool get _atTop => pixels <= minScrollExtent;

  @override
  Drag drag(DragStartDetails details, VoidCallback dragCancelCallback) {
    driver.begin();
    _drove = false;
    return super.drag(details, dragCancelCallback);
  }

  @override
  void applyUserOffset(double delta) {
    // delta > 0: finger moves down.
    if (delta < 0 && !driver.isOpen) {
      final left = driver.drag(delta);
      if (left != delta) _drove = true;
      if (left < 0 && driver.isOpen) super.applyUserOffset(left);
      return;
    }
    if (delta > 0 && _atTop) {
      final left = driver.drag(delta);
      if (left != delta) _drove = true;
      // Nothing left to pull: no overscroll bounce at the top.
      return;
    }
    super.applyUserOffset(delta);
  }

  @override
  void goBallistic(double velocity) {
    // velocity > 0: content flung forward (finger moved up).
    if (!_drove) {
      super.goBallistic(velocity);
      return;
    }
    _drove = false;
    if (driver.isOpen && velocity > 0) {
      // Opened during this fling: let the list keep the momentum.
      super.goBallistic(velocity);
      return;
    }
    driver.end(-velocity);
    super.goBallistic(0);
  }
}
