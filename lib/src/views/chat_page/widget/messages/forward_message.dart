import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

class IsmChatForwardMessage extends StatelessWidget {
  const IsmChatForwardMessage(this.message, {super.key});

  final IsmChatMessageModel message;

  @override
  Widget build(BuildContext context) {
    final timeSpacer = ismChatInlineTimeSpacer(context);
    return Text.rich(
      TextSpan(
        text: message.body,
        // Room for the bubble's time on the last line.
        children: [if (timeSpacer != null) timeSpacer],
      ),
      style: IsmChatStyles.w400Black12,
    );
  }
}
