import 'package:flutter/scheduler.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Per-frame lookups over the open chat's message list, shared by every row
/// built in that frame.
///
/// Each row used to filter the whole list (media-grid grouping, selection,
/// reply parent lookup) on every build, which is O(rows × messages) work per
/// update and made scrolling stutter in long chats. Results are keyed by the
/// frame, list instance and length, so they never outlive the build pass that
/// produced them. Outside a frame (taps, timers) a fresh cache is made per
/// call, matching the old behaviour.
///
/// Internal to the SDK (not exported).
class IsmChatMessageFrameCache {
  IsmChatMessageFrameCache._(this._source, this._length, this._frame);

  final List<IsmChatMessageModel> _source;
  final int _length;
  final Duration? _frame;

  static IsmChatMessageFrameCache? _current;

  /// The cache for [messages] in the current frame.
  static IsmChatMessageFrameCache of(List<IsmChatMessageModel> messages) {
    final scheduler = SchedulerBinding.instance;
    final frame = scheduler.schedulerPhase == SchedulerPhase.idle
        ? null
        : scheduler.currentFrameTimeStamp;
    final cached = _current;
    if (cached != null &&
        frame != null &&
        cached._frame == frame &&
        identical(cached._source, messages) &&
        cached._length == messages.length) {
      return cached;
    }
    return _current =
        IsmChatMessageFrameCache._(messages, messages.length, frame);
  }

  /// [_source] without UI-only date rows, oldest first.
  late final List<IsmChatMessageModel> withoutDateRows = _source
      .where((msg) => msg.customType != IsmChatCustomMessageType.date)
      .toList();

  final Map<IsmChatMessageModel, List<IsmChatMessageModel>> _mediaGroups =
      Map<IsmChatMessageModel, List<IsmChatMessageModel>>.identity();

  /// [IsmChatMediaGridGrouping.collect] for [message], computed once per
  /// frame.
  List<IsmChatMessageModel> mediaGroupFor(IsmChatMessageModel message) =>
      _mediaGroups.putIfAbsent(
        message,
        () => IsmChatMediaGridGrouping.collect(withoutDateRows, message),
      );

  late final Map<String, IsmChatMessageModel> _byMessageId = {
    for (final message in _source)
      if ((message.messageId ?? '').trim().isNotEmpty)
        message.messageId!.trim(): message,
  };

  /// Message with [messageId], if it is in the loaded list.
  IsmChatMessageModel? byMessageId(String messageId) {
    final id = messageId.trim();
    return id.isEmpty ? null : _byMessageId[id];
  }
}
