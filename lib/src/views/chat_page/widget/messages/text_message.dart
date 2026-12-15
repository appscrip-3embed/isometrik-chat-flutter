import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/expanded_text_store.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

class IsmChatTextMessage extends StatefulWidget {
  const IsmChatTextMessage(
    this.message, {
    super.key,
    this.useIntrinsicBubbleWidth = true,
  });

  final IsmChatMessageModel message;

  /// When `false`, width comes from the parent (reply bubble column).
  final bool useIntrinsicBubbleWidth;

  @override
  State<IsmChatTextMessage> createState() => _IsmChatTextMessageState();
}

class _IsmChatTextMessageState extends State<IsmChatTextMessage> {
  /// Expansion is kept in [IsmChatExpandedTextStore] (not on this `State`) so
  /// it survives the row being rebuilt while scrolling.
  void _toggleExpanded(String key, bool isExpanded) {
    setState(() {
      IsmChatExpandedTextStore.setExpanded(key, expanded: !isExpanded);
    });
  }

  /// Default SDK text UI (RichText, mentions, show more/less).
  ///
  /// Used when `textMessageWithLinkBuilder` is null, the message has no valid
  /// web link, or the builder returns null.
  Widget _buildDefaultTextContent(IsmChatMessageModel message) {
    if (!IsmChatUtility.chatPageControllerRegistered) {
      return _buildTextContent(message, forceExpanded: false);
    }
    final controller = IsmChatUtility.chatPageController;
    // The focused in-chat search match must not hide its hit behind
    // "Show more".
    return Obx(() {
      final id = message.messageId ?? '';
      final isActiveMatch = controller.isInMessageSearch &&
          id.isNotEmpty &&
          controller.activeMatchMessageId == id;
      return _buildTextContent(message, forceExpanded: isActiveMatch);
    });
  }

  Widget _buildTextContent(
    IsmChatMessageModel message, {
    required bool forceExpanded,
  }) =>
      Builder(
        builder: (context) {
          final expansionKey = IsmChatExpandedTextStore.keyFor(message);
          final isExpandedByUser =
              IsmChatExpandedTextStore.isExpanded(expansionKey);
          final isExpanded = isExpandedByUser || forceExpanded;
          // Measure overflow with the same content max as image/document/
          // contact ([IsmChatMediaGridLayout.chatMediaBubbleMaxWidth]), without
          // LayoutBuilder — LayoutBuilder + IntrinsicWidth can trigger
          // expensive layout/semantics cycles in fast-scrolling chat lists.
          final themeConstraints = IsmChatConfig
              .chatTheme.chatPageTheme?.messageConstraints?.messageConstraints;
          final maxWidth = themeConstraints?.maxWidth != null &&
                  themeConstraints!.maxWidth.isFinite
              ? themeConstraints.maxWidth
              : IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
                  MediaQuery.sizeOf(context).width,
                  isWeb: IsmChatResponsive.isWeb(context),
                );

          final isOverflowing = _isTextOverflowing(maxWidth, message);

          return Column(
            crossAxisAlignment: message.sentByMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              IsmChatMentionRichText(
                body: message.body,
                searchHighlight: true,
                style: message.style,
                message: message,
                maxLines: isExpanded ? null : 15,
                overflow:
                    isExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
                // Inside [MessageBubble]: room for the time on the last line.
                trailingSpan: ismChatInlineTimeSpacer(context),
              ),
              if (isOverflowing && !forceExpanded)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      padding: IsmChatDimens.edgeInsets0,
                      minimumSize: const Size(0, 0),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: Colors.transparent,
                    ).copyWith(
                      overlayColor: WidgetStateProperty.all(Colors.transparent),
                      splashFactory: NoSplash.splashFactory,
                    ),
                    onPressed: () => _toggleExpanded(expansionKey, isExpanded),
                    child: Text(
                      isExpanded ? 'Show less' : 'Show more',
                      style: message.readTextStyle,
                    ),
                  ),
                ),
            ],
          );
        },
      );

  EdgeInsets _textPadding(BuildContext context) {
    if (widget.useIntrinsicBubbleWidth) {
      return IsmChatDimens.edgeInsets6_2;
    }
    return ismChatInlineTimeReserve(context) != null
        ? IsmChatDimens.edgeInsets4_2
        : IsmChatDimens.edgeInsets4;
  }

  /// Text / emoji keep their usual inset; the link preview sits outside that
  /// horizontal padding so it can fill
  /// [IsmChatMediaGridLayout.chatMediaBubbleMaxWidth] like document / image /
  /// contact / location (parent grows via
  /// [IsmChatMessageModel.isWideMediaBubble] / [hasValidWebLink]).
  Widget _buildMessageBody(BuildContext context, IsmChatMessageModel message) {
    final padding = _textPadding(context);
    if (message.metaData?.isOnelyEmoji == true) {
      return Padding(padding: padding, child: BouncingEmoji(message: message));
    }

    final linkUrl = message.hasValidWebLink ? message.firstValidWebLink : null;
    final text = _buildDefaultTextContent(message);
    if (linkUrl == null) {
      return Padding(padding: padding, child: text);
    }

    final linkPreviewWidth = IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
      MediaQuery.sizeOf(context).width,
      isWeb: IsmChatResponsive.isWeb(context),
    );
    return Padding(
      padding: EdgeInsets.only(top: padding.top, bottom: padding.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.only(left: padding.left, right: padding.right),
            child: text,
          ),
          LinkPreviewView(
            url: linkUrl,
            message: message,
            width: linkPreviewWidth,
            embedded: true,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, message);
    final hasLinkPreview =
        message.metaData?.isOnelyEmoji != true && message.hasValidWebLink;
    // Fixed media width for link-preview bubbles; otherwise shrink-wrap text.
    final mediaWidth = hasLinkPreview
        ? IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
            MediaQuery.sizeOf(context).width,
            isWeb: IsmChatResponsive.isWeb(context),
          )
        : null;

    final body = _buildMessageBody(context, message);
    final sizedBody = mediaWidth != null
        ? ConstrainedBox(
            constraints: BoxConstraints(maxWidth: mediaWidth),
            child: SizedBox(width: double.infinity, child: body),
          )
        : Container(
            width: widget.useIntrinsicBubbleWidth ? null : double.infinity,
            alignment: message.sentByMe
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: body,
          );

    final bubble = BlurFilter.widget(
      isBlured: data?.shouldBlured ?? false,
      sigmaX: data?.sigmaX ?? 3,
      sigmaY: data?.sigmaY ?? 3,
      child: sizedBody,
    );
    return Material(
      color: Colors.transparent,
      child: widget.useIntrinsicBubbleWidth && mediaWidth == null
          ? IntrinsicWidth(child: bubble)
          : bubble,
    );
  }

  bool _isTextOverflowing(double maxWidth, IsmChatMessageModel message) {
    final segments = message.mentionList;
    final textSpan = TextSpan(
      style: message.style,
      children: IsmChatMentionRichText.measurementSpans(
        message.body,
        message.style,
        segments,
      ),
    );

    final textPainter = TextPainter(
      text: textSpan,
      maxLines: 15,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);

    return textPainter.didExceedMaxLines;
  }
}

class BouncingEmoji extends StatefulWidget {
  const BouncingEmoji({super.key, required this.message});
  final IsmChatMessageModel message;

  @override
  State<BouncingEmoji> createState() => _BouncingEmojiState();
}

class _BouncingEmojiState extends State<BouncingEmoji>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _animation;
  bool isMoerThanOneEmoji = false;

  @override
  void initState() {
    super.initState();
    isMoerThanOneEmoji = widget.message.body.length > 2;
    if (!isMoerThanOneEmoji) {
      _controller = AnimationController(
        duration: const Duration(milliseconds: 800),
        vsync: this,
      );
      _animation = Tween(begin: 1.0, end: 1.1).animate(
        CurvedAnimation(parent: _controller!, curve: Curves.easeInOut),
      );
      _bounce();
    }
  }

  /// A few bounces, then rest. It used to repeat forever, scheduling a frame
  /// on every vsync for as long as the row stayed mounted (kept-alive rows
  /// included), so a chat with emoji messages never let the app idle.
  Future<void> _bounce() async {
    for (var i = 0; i < 3; i++) {
      final controller = _controller;
      if (!mounted || controller == null) return;
      await controller.forward();
      if (!mounted) return;
      await controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isMoerThanOneEmoji) {
      return Text(
        widget.message.body,
        style: widget.message.style.copyWith(
          fontSize: IsmChatDimens.thirty,
        ),
      );
    }
    return ScaleTransition(
      scale: _animation!,
      child: Text(
        widget.message.body,
        style: widget.message.style.copyWith(
          fontSize: IsmChatDimens.fortyFive,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }
}
