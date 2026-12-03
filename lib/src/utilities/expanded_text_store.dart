import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Remembers which long messages / captions the user expanded with
/// **Show more** in the open chat.
///
/// Message rows are rebuilt (and their `State` thrown away) as they scroll
/// out of the list's cache extent, so a per-widget flag snapped back to
/// collapsed on every scroll. The flag lives here instead, keyed by message,
/// and is cleared when a chat is opened or the chat page is disposed — so an
/// expanded message stays expanded until the user leaves and reopens the chat.
///
/// Internal to the SDK (not exported).
class IsmChatExpandedTextStore {
  IsmChatExpandedTextStore._();

  static final Set<String> _expanded = <String>{};

  /// Stable key for [message]: the send timestamp survives the pending → sent
  /// transition (where `messageId` goes from null to the server id).
  static String keyFor(IsmChatMessageModel message) =>
      '${message.sentByMe ? 'me' : 'them'}-${message.key}';

  static bool isExpanded(String key) => _expanded.contains(key);

  static void setExpanded(String key, {required bool expanded}) {
    if (expanded) {
      _expanded.add(key);
    } else {
      _expanded.remove(key);
    }
  }

  /// Forget every expansion; called on chat open and chat page dispose.
  static void clear() => _expanded.clear();
}
