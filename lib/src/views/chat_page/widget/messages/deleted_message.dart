import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

class IsmChatDeletedMessage extends StatelessWidget {
  const IsmChatDeletedMessage(this.message, {super.key});

  final IsmChatMessageModel message;

  @override
  Widget build(BuildContext context) {
    // Inside [MessageBubble]: keep the time on this row (WhatsApp-style).
    final timeReserve = ismChatInlineTimeReserve(context);
    final textStyle = message.style.copyWith(fontStyle: FontStyle.italic);
    return Padding(
      padding: timeReserve == null
          ? IsmChatDimens.edgeInsets4
          : IsmChatDimens.edgeInsets4.copyWith(bottom: 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.remove_circle_outline_rounded,
            // Same colour as the label so it follows the host theme
            // (e.g. dark mode) instead of a fixed white/black fallback.
            color: textStyle.color ?? message.textColor,
          ),
          IsmChatDimens.boxWidth4,
          Flexible(
            child: Text(
              message.sentByMe
                  ? IsmChatStrings.deletedMessage
                  : IsmChatStrings.wasDeletedMessage,
              style: textStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (timeReserve != null) SizedBox(width: timeReserve.width),
        ],
      ),
    );
  }
}
