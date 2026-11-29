import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Width of the bottom-right time + delivery/read indicators painted inside
/// [MessageBubble]'s stack. Short reply bubbles must be at least this wide so
/// those overlays are not clipped after reply [minWidth] was relaxed.
double ismChatInnerTimeStatusMinWidth(
  BuildContext context,
  IsmChatMessageModel message,
) =>
    ismChatInnerTimeStatusSize(context, message).width;

/// Size of [IsmChatMessageTimeStatusRow] for [message], plus a leading gap
/// ([IsmChatDimens.ten]) in the width so content never touches the time.
///
/// Measured with the ambient [TextScaler] because the row's [Text] widgets
/// scale with the system font size.
Size ismChatInnerTimeStatusSize(
  BuildContext context,
  IsmChatMessageModel message,
) {
  final status = IsmChatProperties.chatPageProperties.messageStatus;
  if (status?.shouldShowTimeStatusInner == false) {
    return Size.zero;
  }

  final textScaler = MediaQuery.textScalerOf(context);
  final textDirection = Directionality.of(context);
  var width = IsmChatDimens.ten;
  var height = 0.0;

  if (status?.shouldShowMessageTime ?? true) {
    if (message.messageUpdated) {
      final editedPainter = TextPainter(
        text: TextSpan(
          text: IsmChatStrings.messageEdited,
          style: message.timeStyle.copyWith(fontStyle: FontStyle.italic),
        ),
        maxLines: 1,
        textScaler: textScaler,
        textDirection: textDirection,
      )..layout();
      width += editedPainter.width + IsmChatDimens.four;
      if (editedPainter.height > height) height = editedPainter.height;
      editedPainter.dispose();
    }

    final painter = TextPainter(
      text: TextSpan(
        text: message.sentAt.toTimeString,
        style: message.timeStyle,
      ),
      maxLines: 1,
      textScaler: textScaler,
      textDirection: textDirection,
    )..layout();
    width += painter.width;
    if (painter.height > height) height = painter.height;
    painter.dispose();
  }

  final showDelivery = (status?.shouldShowMessgaeStatus ?? true) &&
      message.sentByMe &&
      ![
        IsmChatCustomMessageType.oneToOneCall,
        IsmChatCustomMessageType.deletedForEveryone,
      ].contains(message.customType);

  if (showDelivery) {
    final checkSize =
        IsmChatConfig.chatTheme.chatPageTheme?.messageStatusTheme?.checkSize ??
            IsmChatDimens.forteen;
    if (message.messageId?.isEmpty == true ||
        IsmChatProperties.chatPageProperties.features
            .contains(IsmChatFeature.showMessageStatus)) {
      width += IsmChatDimens.two + checkSize;
      if (checkSize > height) height = checkSize;
    }
  }

  return Size(width, height);
}
