import 'dart:ui' show VoidCallback;

/// Messages being sent right now, so no message is posted twice.
///
/// A live send stores its row in the pending box before it uploads and
/// posts. The pending flush (chat open, reconnect, app start) sends every row
/// it finds there, so a flush during a live send posted the message again.
///
/// Live sends call [hold] **before** saving the pending row and release it
/// when the send has finished, failed or stopped early. The flush calls
/// [tryClaim] and leaves the row alone when that returns false.
class IsmChatInFlightSends {
  IsmChatInFlightSends._();

  /// Live holds per message. Counted: discarding a cancelled upload overlaps
  /// the send it belongs to.
  static final Map<String, int> _live = {};

  /// Rows the pending flush is sending.
  static final Set<String> _flushing = {};

  /// Flushes that skipped a held row, run once it is released.
  static final Map<String, VoidCallback> _onReleased = {};

  static String _key(String? conversationId, int sentAt) =>
      '${conversationId ?? ''}:$sentAt';

  /// Marks a message as being sent live. Returns its release; calling that
  /// more than once is safe.
  static VoidCallback hold(String? conversationId, int sentAt) {
    final key = _key(conversationId, sentAt);
    _live[key] = (_live[key] ?? 0) + 1;
    var released = false;
    return () {
      if (released) return;
      released = true;
      final left = (_live[key] ?? 1) - 1;
      if (left > 0) {
        _live[key] = left;
        return;
      }
      _live.remove(key);
      _onReleased.remove(key)?.call();
    };
  }

  /// Claims a pending row for the flush. False when it is already being sent.
  ///
  /// [onReleased] runs when the live send that blocked the claim ends: the
  /// event that started this flush does not come again, so a row whose live
  /// send failed would otherwise stay unsent.
  static bool tryClaim(
    String? conversationId,
    int sentAt, {
    VoidCallback? onReleased,
  }) {
    final key = _key(conversationId, sentAt);
    if (_live.containsKey(key)) {
      if (onReleased != null) _onReleased[key] = onReleased;
      return false;
    }
    return _flushing.add(key);
  }

  /// Ends a claim made with [tryClaim].
  static void releaseClaim(String? conversationId, int sentAt) =>
      _flushing.remove(_key(conversationId, sentAt));
}
