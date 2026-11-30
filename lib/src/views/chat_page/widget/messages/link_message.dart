import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatLinkMessage extends StatelessWidget {
  const IsmChatLinkMessage(
    this.message, {
    super.key,
  });

  final IsmChatMessageModel message;

  @override
  Widget build(BuildContext context) {
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, message);
    return Material(
      color: Colors.transparent,
      child: BlurFilter.widget(
        isBlured: data?.shouldBlured ?? false,
        sigmaX: data?.sigmaX ?? 3,
        sigmaY: data?.sigmaY ?? 3,
        child: Container(
          constraints: BoxConstraints(
            minHeight: (IsmChatResponsive.isWeb(context))
                ? MediaQuery.sizeOf(context).height * .04
                : MediaQuery.sizeOf(context).height * .05,
          ),
          child: LinkPreviewView(
            // [LinkPreviewView] lowercases + normalizes before fetch; keep raw body.
            url: message.body.trim(),
            message: message,
            // Preview card already shows the URL at the bottom; skip duplicate top link.
            embedded: true,
          ),
        ),
      ),
    );
  }
}
