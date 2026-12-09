import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// The band above the first message that was unread when the chat opened,
/// e.g. "3 unread messages".
class IsmChatUnreadDivider extends StatelessWidget {
  const IsmChatUnreadDivider({super.key, required this.count, this.color});

  /// Unread messages when the chat opened.
  final int count;

  /// Band and label tint; the chat theme's primary color by default.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint =
        color ??
        IsmChatConfig.chatTheme.primaryColor ??
        IsmChatColors.primaryColorLight;
    final label = IsmChatStrings.unreadMessagesLabel(count);
    return Semantics(
      header: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(vertical: 6),
        color: tint.withValues(alpha: 0.12),
        alignment: Alignment.center,
        child: Text(
          label,
          style: IsmChatStyles.w500Black12.copyWith(color: tint),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
