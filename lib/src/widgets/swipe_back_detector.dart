import 'package:flutter/widgets.dart';

/// Swipe right to go back, for chat screens that veto the route's own back
/// gesture (a `PopScope` with `canPop: false` turns off the iOS edge swipe).
///
/// Calls [onSwipeRight] only for a deliberate swipe: at least
/// [minDistance] logical pixels to the right, released at [minVelocity] or
/// faster. Inner horizontal gestures, such as swipe-to-reply on a message,
/// win the gesture arena first. With a null [onSwipeRight] the child is
/// returned unchanged.
class IsmChatSwipeBackDetector extends StatefulWidget {
  const IsmChatSwipeBackDetector({
    super.key,
    required this.child,
    this.onSwipeRight,
    this.minDistance = 100,
    this.minVelocity = 300,
  });

  final Widget child;
  final VoidCallback? onSwipeRight;

  /// Rightward drag distance needed, in logical pixels.
  final double minDistance;

  /// Release velocity needed, in logical pixels per second.
  final double minVelocity;

  @override
  State<IsmChatSwipeBackDetector> createState() =>
      _IsmChatSwipeBackDetectorState();
}

class _IsmChatSwipeBackDetectorState extends State<IsmChatSwipeBackDetector> {
  double _dragDistance = 0;

  @override
  Widget build(BuildContext context) {
    final onSwipeRight = widget.onSwipeRight;
    if (onSwipeRight == null) return widget.child;
    return GestureDetector(
      onHorizontalDragStart: (_) => _dragDistance = 0,
      onHorizontalDragUpdate: (details) {
        // Rightward movement only.
        if (details.delta.dx > 0) _dragDistance += details.delta.dx;
      },
      onHorizontalDragEnd: (details) {
        if (_dragDistance >= widget.minDistance &&
            details.velocity.pixelsPerSecond.dx >= widget.minVelocity) {
          onSwipeRight();
        }
        _dragDistance = 0;
      },
      child: widget.child,
    );
  }
}
