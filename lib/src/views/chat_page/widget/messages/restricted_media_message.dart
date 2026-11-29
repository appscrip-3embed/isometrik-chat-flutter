import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

/// Bubble content for a message whose media is past the owner's storage
/// allowance (`restricted: true`).
///
/// The server blanks the media/thumbnail URLs for such attachments, so the chat
/// must not render a broken image. This shows a neutral "media unavailable"
/// placeholder and preserves any caption/text on the message.
///
/// Rendered centrally by [IsmChatMessageWrapper] for media messages whose
/// attachments report [AttachmentModel.restricted].
class IsmChatRestrictedMediaMessage extends StatelessWidget {
  const IsmChatRestrictedMediaMessage(this.message, {super.key});

  final IsmChatMessageModel message;

  @override
  Widget build(BuildContext context) {
    final caption = message.attachmentDisplayCaption;
    final textColor = message.textColor ?? IsmChatColors.greyColor;
    // Inside [MessageBubble] with a caption: time on the caption's last line.
    final timeSpacer = ismChatInlineTimeSpacer(context);
    return Padding(
      padding: timeSpacer == null
          ? IsmChatDimens.edgeInsets4
          : IsmChatDimens.edgeInsets4.copyWith(bottom: 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: IsmChatDimens.edgeInsets8,
            decoration: BoxDecoration(
              color: textColor.applyIsmOpacity(0.08),
              borderRadius: BorderRadius.circular(IsmChatDimens.eight),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.hide_image_outlined,
                  size: IsmChatDimens.twenty,
                  color: textColor,
                ),
                IsmChatDimens.boxWidth8,
                Flexible(
                  child: Text(
                    'Media unavailable',
                    style: message.style.copyWith(fontStyle: FontStyle.italic),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          if (caption.isNotEmpty) ...[
            IsmChatDimens.boxHeight4,
            Text.rich(
              TextSpan(
                text: caption,
                children: [if (timeSpacer != null) timeSpacer],
              ),
              style: message.style,
            ),
          ],
        ],
      ),
    );
  }
}
