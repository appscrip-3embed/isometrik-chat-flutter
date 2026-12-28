import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/expanded_text_store.dart';
import 'package:isometrik_chat_flutter/src/utilities/local_bytes_cache.dart';
import 'package:isometrik_chat_flutter/src/utilities/media_aspect_ratio_cache.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

class IsmChatVideoMessage extends StatefulWidget {
  const IsmChatVideoMessage(this.message, {super.key});

  final IsmChatMessageModel message;

  @override
  State<IsmChatVideoMessage> createState() => _IsmChatVideoMessageState();
}

class _IsmChatVideoMessageState extends State<IsmChatVideoMessage> {
  /// Video shape (width / height); null until known (frame is square).
  double? _aspectRatio;

  /// Thumbnail currently being measured, so each one is read only once.
  String? _measuringThumbnail;

  @override
  void initState() {
    super.initState();
    _syncAspectRatio();
  }

  @override
  void didUpdateWidget(covariant IsmChatVideoMessage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_aspectRatio == null) _syncAspectRatio();
  }

  /// Attachment metadata first; otherwise measure the thumbnail, which keeps
  /// the video's shape (local bytes before upload, network URL after).
  void _syncAspectRatio() {
    final attachment = widget.message.attachments?.firstOrNull;
    final meta = attachment?.mediaAspectRatio;
    if (meta != null && meta > 0) {
      _aspectRatio = meta;
      return;
    }
    final thumbnail = attachment?.thumbnailUrl ?? '';
    if (thumbnail.isEmpty) return;
    // Measured by an earlier copy (e.g. the long-press Hero/focus menu):
    // start at the final size instead of square-then-resize.
    final measured = IsmChatMediaAspectRatioCache.lookup(source: thumbnail);
    if (measured != null) {
      _aspectRatio = measured;
      return;
    }
    if (thumbnail == _measuringThumbnail) return;
    _measuringThumbnail = thumbnail;
    final ratio = thumbnail.isValidUrl
        ? IsmChatImageAttachmentDimensions.aspectRatioFromProvider(
            CachedNetworkImageProvider(thumbnail),
          )
        : IsmChatImageAttachmentDimensions.aspectRatioFromBytesCodec(
            IsmChatLocalBytesCache.decode(thumbnail),
          );
    unawaited(ratio.then((value) {
      if (value == null || value <= 0) return;
      IsmChatMediaAspectRatioCache.store(value, source: thumbnail);
      if (!mounted || _aspectRatio != null) return;
      setState(() => _aspectRatio = value);
    }));
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, message);
    final thumbnailUrl = message.attachments?.firstOrNull?.thumbnailUrl ?? '';
    final isNetworkThumbnail = thumbnailUrl.isValidUrl;
    final frame = _frameSize(context);
    // Inside [MessageBubble]: time pill on an uncaptioned video.
    final timeChip = ismChatOnMediaTimeChip(context);
    return Material(
      color: Colors.transparent,
      child: BlurFilter(
        isBlured: data?.shouldBlured ?? false,
        sigmaX: data?.sigmaX ?? 10,
        sigmaY: data?.sigmaY ?? 10,
        // Caption width is capped at the thumbnail width.
        child: IsmChatMediaCaptionLayout(
          // Keep media interactions isolated to thumbnail.
          media: IsmChatTapHandler(
            onTap: () {
              IsmChatThreadCoordinator.openMediaPreviewFromThread(message);
            },
            onLongPress: () {
              if (IsmChatUtility.chatPageControllerRegistered) {
                IsmChatUtility.chatPageController.onMessageLongPress(
                  context,
                  message,
                );
              }
            },
            child: Container(
              // Gap before the caption / time strip; none under a time pill.
              margin: timeChip == null ? IsmChatDimens.edgeInsetsBottom4 : null,
              // Tight frame: IsmChatImage fills it with BoxFit.cover, so
              // out-of-range shapes are center-cropped like images.
              child: SizedBox(
                width: frame.width,
                height: frame.height,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Fill the frame: IsmChatImage is a fixed 0.6×width
                    // square, which left bands inside larger frames.
                    Positioned.fill(
                      child: IsmChatImage(
                        thumbnailUrl,
                        isNetworkImage: isNetworkThumbnail,
                        isBytes: !isNetworkThumbnail,
                      ),
                    ),
                    Icon(
                      Icons.play_circle,
                      size: IsmChatDimens.sixty,
                      color: IsmChatColors.whiteColor,
                    ),
                    if (message.isUploading == true)
                      Center(
                        child: IsmChatUploadIndicator(
                          sentAt: message.sentAt,
                          fallback: SizedBox(
                            width: 30,
                            height: 30,
                            child: IsmChatUtility.circularProgressBar(
                              IsmChatColors.blackColor,
                              IsmChatColors.whiteColor,
                            ),
                          ),
                        ),
                      ),
                    if (timeChip != null) timeChip,
                  ],
                ),
              ),
            ),
          ),
          caption: ismChatShowsMediaCaption(message)
              ? Padding(
                  padding: IsmChatDimens.edgeInsetsTop5,
                  // Long-caption expansion lives in [IsmChatExpandedTextStore]
                  // so it survives the row being rebuilt while scrolling.
                  child: Builder(builder: (context) {
                    final expansionKey =
                        IsmChatExpandedTextStore.keyFor(message);
                    final isExpanded =
                        IsmChatExpandedTextStore.isExpanded(expansionKey);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IsmChatMentionRichText(
                          body: message.attachmentDisplayCaption,
                          searchHighlight: true,
                          style: message.style,
                          message: message,
                          textAlign: TextAlign.start,
                          overflow: isExpanded
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                          maxLines: isExpanded ? null : 3,
                          // Room for the bubble's time on the last line.
                          trailingSpan: ismChatInlineTimeSpacer(context),
                        ),
                        if (_isCaptionOverflowing(context))
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                padding: IsmChatDimens.edgeInsets0,
                                minimumSize: const Size(0, 0),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => setState(() {
                                IsmChatExpandedTextStore.setExpanded(
                                  expansionKey,
                                  expanded: !isExpanded,
                                );
                              }),
                              child: Text(
                                isExpanded ? 'Show less' : 'Show more',
                                style: message.readTextStyle,
                              ),
                            ),
                          ),
                      ],
                    );
                  }),
                )
              : null,
        ),
      ),
    );
  }

  /// Returns true if caption exceeds 3 lines so we can show "Show more" button.
  bool _isCaptionOverflowing(BuildContext context) {
    final caption = widget.message.attachmentDisplayCaption;
    if (caption.isEmpty) return false;

    final textPainter = TextPainter(
      text: TextSpan(
        style: widget.message.style,
        children: IsmChatMentionRichText.measurementSpans(
          caption,
          widget.message.style,
          widget.message.mentionListForBody(caption),
        ),
      ),
      maxLines: 3,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: _frameSize(context).width);

    return textPainter.didExceedMaxLines;
  }

  /// Mobile: same frame as image bubbles (3/4 width, height from the video's
  /// shape clamped to 3:4…16:9). Web keeps its square thumbnail.
  Size _frameSize(BuildContext context) {
    if (IsmChatResponsive.isWeb(context)) {
      final byScreen = MediaQuery.sizeOf(context).width * .25;
      final byTheme = IsmChatDimens.twoHundredTwenty;
      return Size.square(byScreen < byTheme ? byScreen : byTheme);
    }
    return IsmChatMediaGridLayout.chatMediaFrameSize(
      screenWidth: MediaQuery.sizeOf(context).width,
      isWeb: false,
      aspectRatio: _aspectRatio,
    );
  }
}
