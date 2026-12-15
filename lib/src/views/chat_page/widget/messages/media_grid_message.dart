import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/expanded_text_store.dart';
import 'package:isometrik_chat_flutter/src/utilities/image_decode_size.dart';
import 'package:isometrik_chat_flutter/src/utilities/local_bytes_cache.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

/// Widget to display multiple images/videos in a grid layout similar to WhatsApp
class IsmChatMediaGridMessage extends StatefulWidget {
  const IsmChatMediaGridMessage({
    super.key,
    required this.messages,
    required this.sentByMe,
    this.gridHostMessage,
  });

  final List<IsmChatMessageModel> messages;
  final bool sentByMe;

  /// When set, grid taps open preview within this multi-attachment message.
  final IsmChatMessageModel? gridHostMessage;

  @override
  State<IsmChatMediaGridMessage> createState() =>
      _IsmChatMediaGridMessageState();
}

class _IsmChatMediaGridMessageState extends State<IsmChatMediaGridMessage> {
  /// A tile's own upload ring. An album has one, below the grid, so its
  /// tiles keep a plain spinner.
  Widget _uploadIndicator(IsmChatMessageModel message) {
    final spinner = SizedBox(
      width: 30,
      height: 30,
      child: IsmChatUtility.circularProgressBar(
        IsmChatColors.blackColor,
        IsmChatColors.whiteColor,
      ),
    );
    if (widget.gridHostMessage != null) return spinner;
    return IsmChatUploadIndicator(
      sentAt: message.sentAt,
      size: 36,
      background: null,
      fallback: spinner,
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.messages;
    if (messages.isEmpty) {
      return const SizedBox.shrink();
    }

    final totalCount = messages.length;
    final crossAxisCount = IsmChatMediaGridLayout.crossAxisCount;

    // Determine display count and remaining count based on total
    int displayCount;
    int remainingCount;

    if (totalCount == 1) {
      displayCount = 1;
      remainingCount = 0;
    } else if (totalCount == 2) {
      displayCount = 2;
      remainingCount = 0;
    } else if (totalCount == 3) {
      // For 3 items, show 2 items with "+1" overlay
      displayCount = 2;
      remainingCount = 1;
    } else {
      // For 4+ items, show 2x2 grid (4 items) with "+X" overlay on 4th item
      displayCount = 4;
      remainingCount = totalCount > 4 ? totalCount - 4 : 0;
    }

    // Calculate aspect ratio for grid images
    // For 2-row grid (4 images): use base aspect ratio
    // For 2-column, 1-row (2 images): use half aspect ratio to make height double
    // Smaller aspect ratio = taller images
    // Relationship: 1-row height = 2x (per-row height of 2-row grid)
    final aspectRatio =
        IsmChatMediaGridLayout.childAspectRatioForDisplayCount(displayCount);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final gridWidth = IsmChatMediaGridLayout.multipleAttachmentGridWidth(
      screenWidth,
      isWeb: IsmChatResponsive.isWeb(context),
    );

    // Inside [MessageBubble]: time pill on an uncaptioned grid.
    final timeChip = ismChatOnMediaTimeChip(context);

    // Caption is left-aligned under the grid and capped at the grid width.
    // Sender alignment is already handled by parent message bubble.
    return IsmChatMediaCaptionLayout(
      media: Padding(
        // Gap before the caption / time strip; none under a time pill.
        padding: EdgeInsets.only(bottom: timeChip == null ? 3 : 0),
        child: Stack(
          children: [
            SizedBox(
              width: gridWidth,
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: IsmChatMediaGridLayout.crossAxisSpacing,
                  mainAxisSpacing: IsmChatMediaGridLayout.crossAxisSpacing,
                  childAspectRatio: aspectRatio,
                ),
                itemCount: displayCount,
                itemBuilder: (context, index) {
                  final message = messages[index];
                  final isImage =
                      message.customType == IsmChatCustomMessageType.image;
                  final isVideo =
                      message.customType == IsmChatCustomMessageType.video;

                  if (!isImage && !isVideo) {
                    return const SizedBox.shrink();
                  }

                  final mediaUrl = isImage
                      ? message.attachments?.firstOrNull?.mediaUrl ?? ''
                      : message.attachments?.firstOrNull?.thumbnailUrl ?? '';

                  // Check if it's a valid network URL
                  final isNetworkImage = mediaUrl.isValidUrl;

                  // For web, check if it's bytes (stored as string representation)
                  final isBytes = !isNetworkImage &&
                      IsmChatResponsive.isWeb(context) &&
                      mediaUrl.isNotEmpty &&
                      (mediaUrl.startsWith('[') || mediaUrl.contains('blob'));

                  // Check if it's a local file path that exists
                  final isLocalFile = !isNetworkImage &&
                      !isBytes &&
                      mediaUrl.isNotEmpty &&
                      !kIsWeb;

                  // Check if we should show remaining count overlay
                  // For 3 items: show on index 1 (second item)
                  // For 4+ items: show on index 3 (fourth item)
                  final showRemainingCount = remainingCount > 0 &&
                      ((totalCount == 3 && index == 1) ||
                          (totalCount >= 4 && index == 3));

                  return IsmChatTapHandler(
                    onTap: () {
                      if (!IsmChatUtility.chatPageControllerRegistered) {
                        return;
                      }
                      final host = widget.gridHostMessage;
                      if (host != null) {
                        var previewIndex = index;
                        if (showRemainingCount) {
                          previewIndex = totalCount == 3 ? 2 : 4;
                        }
                        IsmChatUtility.chatPageController
                            .tapForMediaPreviewAttachments(host, previewIndex);
                        return;
                      }
                      // If tapping on the "+X" item, open preview starting from the next item
                      IsmChatMessageModel messageToShow;
                      if (showRemainingCount) {
                        if (totalCount == 3) {
                          messageToShow = messages[2];
                        } else {
                          messageToShow =
                              messages.length > 4 ? messages[4] : message;
                        }
                      } else {
                        messageToShow = message;
                      }
                      IsmChatUtility.chatPageController
                          .tapForMediaPreview(messageToShow);
                    },
                    onLongPress: () {
                      if (!IsmChatUtility.chatPageControllerRegistered) {
                        return;
                      }
                      // Focus menu should preview the whole grid (host or first tile).
                      final anchor = widget.gridHostMessage ??
                          (widget.messages.length >= 2
                              ? widget.messages.first
                              : message);
                      IsmChatUtility.chatPageController.onMessageLongPress(
                        context,
                        anchor,
                      );
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: _buildGridImage(
                            mediaUrl,
                            isNetworkImage,
                            isBytes,
                            isLocalFile,
                          ),
                        ),
                        if (showRemainingCount)
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Center(
                              child: Text(
                                '+$remainingCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                  shadows: [
                                    Shadow(
                                      offset: Offset(1, 1),
                                      blurRadius: 2,
                                      color: Colors.black54,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (isVideo && !showRemainingCount)
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.play_circle,
                                size: 40,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        if (message.isUploading == true && !showRemainingCount)
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Center(
                              child: _uploadIndicator(message),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (timeChip != null) timeChip,
          ],
        ),
      ),
      // Caption from metadata only (captionMessage); body duplicates or holds
      // batch placeholders and must not be shown here.
      caption: _hasCaption(messages)
          ? Padding(
              padding: const EdgeInsets.only(left: 4, right: 4, top: 0),
              child: _buildCaption(context, gridWidth - 8),
            )
          : null,
    );
  }

  bool _hasCaption(List<IsmChatMessageModel> messages) =>
      ismChatMediaGridHasCaption(messages, host: widget.gridHostMessage);

  Widget _buildCaption(BuildContext context, double captionWidth) {
    final messages = widget.messages;
    final host = widget.gridHostMessage;
    final hostCaption = host?.mediaGridCaption ?? '';
    // Host metadata caption (AttachmentMessage:Multiple) or grouped tiles.
    final messageWithCaption = hostCaption.isNotEmpty
        ? host!
        : messages.firstWhere(
            (msg) => msg.mediaGridCaption.isNotEmpty,
            orElse: () => messages.last,
          );

    final caption = messageWithCaption.mediaGridCaption;
    if (caption.isEmpty) {
      return const SizedBox.shrink();
    }

    // Long-caption expansion lives in [IsmChatExpandedTextStore] so it
    // survives the row being rebuilt while scrolling.
    final expansionKey = IsmChatExpandedTextStore.keyFor(messageWithCaption);
    final isExpanded = IsmChatExpandedTextStore.isExpanded(expansionKey);
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IsmChatMentionRichText(
            body: caption,
            searchHighlight: true,
            style: messageWithCaption.style,
            message: messageWithCaption,
            textAlign: TextAlign.start,
            overflow: isExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
            maxLines: isExpanded ? null : 3,
            // Room for the bubble's time on the last line.
            trailingSpan: ismChatInlineTimeSpacer(context),
          ),
          if (_isCaptionOverflowing(
            caption,
            messageWithCaption,
            captionWidth,
          ))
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
                  style: messageWithCaption.readTextStyle,
                ),
              ),
            ),
        ],
      );
  }

  /// Returns true if caption exceeds 3 lines so we can show "Show more" button.
  bool _isCaptionOverflowing(
    String caption,
    IsmChatMessageModel message,
    double maxWidth,
  ) {
    if (caption.isEmpty) return false;
    final textPainter = TextPainter(
      text: TextSpan(
        style: message.style,
        children: IsmChatMentionRichText.measurementSpans(
          caption,
          message.style,
          message.mentionListForBody(caption),
        ),
      ),
      maxLines: 3,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    return textPainter.didExceedMaxLines;
  }

  Widget _buildGridImage(
    String imageUrl,
    bool isNetworkImage,
    bool isBytes,
    bool isLocalFile,
  ) =>
      // Tiles have a fixed size; decode at that size instead of the full
      // photo for each of the four tiles.
      LayoutBuilder(
        builder: (context, constraints) => _buildSizedGridImage(
          imageUrl,
          isNetworkImage,
          isBytes,
          isLocalFile,
          IsmChatImageDecodeSize.cover(context, constraints.biggest),
        ),
      );

  Widget _buildSizedGridImage(
    String imageUrl,
    bool isNetworkImage,
    bool isBytes,
    bool isLocalFile,
    int? decodeWidth,
  ) {
    if (isNetworkImage) {
      return CachedNetworkImage(
        imageUrl: imageUrl,
        fit: BoxFit.cover,
        memCacheWidth: decodeWidth,
        placeholder: (context, url) => Container(
          color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
          child: const Center(
            child: SizedBox(
              width: 30,
              height: 30,
              child: CircularProgressIndicator.adaptive(
                strokeWidth: 2.5,
              ),
            ),
          ),
        ),
        errorWidget: (context, url, error) => Container(
          color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
          child: const Icon(Icons.error_outline),
        ),
      );
    } else if (isBytes) {
      final bytes = IsmChatLocalBytesCache.decode(imageUrl);
      if (bytes.isEmpty) {
        return Container(
          color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
          child: const Icon(Icons.error_outline),
        );
      }
      return Image.memory(
        bytes,
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
      );
    } else if (isLocalFile) {
      // Check if file exists before trying to load it
      final file = File(imageUrl);
      if (file.existsSync()) {
        try {
          return Image.file(
            file,
            fit: BoxFit.cover,
            cacheWidth: decodeWidth,
            errorBuilder: (context, error, stackTrace) => Container(
              color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
              child: const Icon(Icons.error_outline),
            ),
          );
        } catch (e) {
          return Container(
            color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
            child: const Icon(Icons.error_outline),
          );
        }
      } else {
        // File doesn't exist - might be a network URL that wasn't detected properly
        // Try treating it as network URL
        if (imageUrl.isNotEmpty) {
          return CachedNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.cover,
            memCacheWidth: decodeWidth,
            placeholder: (context, url) => Container(
              color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
              child: const Center(
                child: CircularProgressIndicator.adaptive(),
              ),
            ),
            errorWidget: (context, url, error) => Container(
              color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
              child: const Icon(Icons.error_outline),
            ),
          );
        }
        return Container(
          color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
          child: const Icon(Icons.error_outline),
        );
      }
    } else {
      // Fallback - try as network URL if URL is not empty
      if (imageUrl.isNotEmpty) {
        return CachedNetworkImage(
          imageUrl: imageUrl,
          fit: BoxFit.cover,
          memCacheWidth: decodeWidth,
          placeholder: (context, url) => Container(
            color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
            child: const Center(
              child: CircularProgressIndicator.adaptive(),
            ),
          ),
          errorWidget: (context, url, error) => Container(
            color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
            child: const Icon(Icons.error_outline),
          ),
        );
      }
      return Container(
        color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
        child: const Icon(Icons.error_outline),
      );
    }
  }
}
