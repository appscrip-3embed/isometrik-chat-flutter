import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatLinkMessage extends StatelessWidget {
  const IsmChatLinkMessage(
    this.message, {
    super.key,
    this.textStyle,
  });

  final IsmChatMessageModel message;

  /// Text style for the preview when drawn outside a chat bubble (thread
  /// panel); see [LinkPreviewView.textStyle].
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, message);
    // Same width as document / single image / contact / location. Also listed
    // on [IsmChatMessageModel.isWideMediaBubble] so the parent bubble can grow.
    // Pass the width into [LinkPreviewView] so the preview card fills it
    // (reuse the same helper — do not hard-code a screen fraction here).
    final maxWidth = IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
      MediaQuery.sizeOf(context).width,
      isWeb: IsmChatResponsive.isWeb(context),
    );
    return Material(
      color: Colors.transparent,
      child: BlurFilter.widget(
        isBlured: data?.shouldBlured ?? false,
        sigmaX: data?.sigmaX ?? 3,
        sigmaY: data?.sigmaY ?? 3,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(
              minHeight: (IsmChatResponsive.isWeb(context))
                  ? MediaQuery.sizeOf(context).height * .04
                  : MediaQuery.sizeOf(context).height * .05,
            ),
            child: LinkPreviewView(
              // [LinkPreviewView] lowercases + normalizes before fetch; keep raw body.
              url: message.body.trim(),
              message: message,
              width: maxWidth,
              // Preview card already shows the URL at the bottom; skip duplicate top link.
              embedded: true,
              textStyle: textStyle,
            ),
          ),
        ),
      ),
    );
  }
}
