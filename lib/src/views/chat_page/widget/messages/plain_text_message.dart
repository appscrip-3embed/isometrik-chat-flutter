import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

/// Plain Text (code block) bubble: a `<>` tile, "Plain Text" and
/// `N lines`, with the optional caption below. Tap opens
/// [IsmChatPlainTextView] with the full text and a copy action.
///
/// The block itself is `message.body` (sent by the web composer); the caption
/// is `metaData.captionMessage`. Card colours follow the document bubble
/// (`fileAttachmentInsetColor` / `fileAttachmentNameStyle` /
/// `fileAttachmentMetaStyle`); the tile uses [IsmChatPlainTextTheme].
class IsmChatPlainTextMessage extends StatelessWidget {
  const IsmChatPlainTextMessage(this.message, {super.key});

  final IsmChatMessageModel message;

  @override
  Widget build(BuildContext context) {
    final theme = IsmChatThemeResolver.plainTextFromConfig(context);
    final caption = message.plainTextCaption;
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, message);
    final maxWidth = IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
      MediaQuery.sizeOf(context).width,
      isWeb: IsmChatResponsive.isWeb(context),
    );
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(IsmChatDimens.eight),
      child: ColoredBox(
        color: message.fileAttachmentInsetColor,
        child: Padding(
          padding: IsmChatDimens.edgeInsets10,
          child: Row(
            children: [
              Container(
                width: IsmChatDimens.thirtyTwo,
                height: IsmChatDimens.thirtyTwo,
                decoration: BoxDecoration(
                  color: theme.iconBackgroundColor,
                  borderRadius: BorderRadius.circular(IsmChatDimens.six),
                ),
                child: Icon(
                  Icons.code_rounded,
                  size: IsmChatDimens.twenty,
                  color: theme.iconColor,
                ),
              ),
              IsmChatDimens.boxWidth12,
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      IsmChatStrings.plainText,
                      style: message.fileAttachmentNameStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    IsmChatDimens.boxHeight2,
                    Text(
                      IsmChatStrings.plainTextLineCount(
                        message.plainTextLineCount,
                      ),
                      style: message.fileAttachmentMetaStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return BlurFilter.widget(
      isBlured: data?.shouldBlured ?? false,
      sigmaX: data?.sigmaX ?? 3,
      sigmaY: data?.sigmaY ?? 3,
      child: IsmChatTapHandler(
        onTap: () => IsmChatPlainTextView.open(message.body),
        onLongPress: () {
          if (IsmChatUtility.chatPageControllerRegistered) {
            IsmChatUtility.chatPageController.onMessageLongPress(
              context,
              message,
            );
          }
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                card,
                if (caption.isNotEmpty)
                  Padding(
                    padding: IsmChatDimens.edgeInsetsTop5,
                    child: IsmChatMentionRichText(
                      body: caption,
                      searchHighlight: true,
                      style: message.style,
                      message: message,
                      textAlign: TextAlign.start,
                      // Room for the bubble's time on the last line.
                      trailingSpan: ismChatInlineTimeSpacer(context),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
