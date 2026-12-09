import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

class IsmChatSocialMessage extends StatelessWidget {
  const IsmChatSocialMessage(this.message, {super.key});

  final IsmChatMessageModel message;

  @override
  Widget build(BuildContext context) {
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, message);
    // Inside [MessageBubble] it sizes like a text bubble: no min height, the
    // time kept on the last line. Standalone keeps the legacy look.
    final inBubble = IsmChatBubbleScope.maybeOf(context) != null;
    return Material(
      color: Colors.transparent,
      child: IntrinsicWidth(
        child: BlurFilter.widget(
          isBlured: data?.shouldBlured ?? false,
          sigmaX: data?.sigmaX ?? 3,
          sigmaY: data?.sigmaY ?? 3,
          child: Container(
            alignment:
                message.sentByMe ? Alignment.centerRight : Alignment.centerLeft,
            constraints: inBubble
                ? null
                : BoxConstraints(
                    minHeight: (IsmChatResponsive.isWeb(context))
                        ? MediaQuery.sizeOf(context).height * .04
                        : MediaQuery.sizeOf(context).height * .05,
                  ),
            padding: inBubble
                ? IsmChatDimens.edgeInsets6_2
                : IsmChatDimens.edgeInsets4,
            child: IsmChatMentionRichText(
              body: message.body,
              searchHighlight: true,
              style: message.style,
              message: message,
              trailingSpan: ismChatInlineTimeSpacer(context),
            ),
          ),
        ),
      ),
    );
  }
}
