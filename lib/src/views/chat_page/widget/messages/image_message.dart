import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/image_decode_size.dart';
import 'package:isometrik_chat_flutter/src/utilities/local_bytes_cache.dart';
import 'package:isometrik_chat_flutter/src/utilities/media_aspect_ratio_cache.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

class IsmChatImageMessage extends StatefulWidget {
  const IsmChatImageMessage(this.message, {super.key});

  final IsmChatMessageModel message;

  @override
  State<IsmChatImageMessage> createState() => _IsmChatImageMessageState();
}

class _IsmChatImageMessageState extends State<IsmChatImageMessage> {
  late final ValueNotifier<bool> _isExpandedNotifier;

  @override
  void initState() {
    super.initState();
    _isExpandedNotifier = ValueNotifier(false);
  }

  @override
  void dispose() {
    _isExpandedNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final isSticker = message.isStickerMessage;
    final isGif = message.isGifMessage;
    final isWeb = IsmChatResponsive.isWeb(context);
    final maxWidth = isSticker
        ? IsmChatDimens.hundredFourty
        : IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
            MediaQuery.sizeOf(context).width,
            isWeb: isWeb,
          );
    final maxHeight = isSticker
        ? IsmChatDimens.hundredFourty
        : IsmChatMediaGridLayout.chatMediaMaxHeight(
            MediaQuery.sizeOf(context).width,
            isWeb: isWeb,
          );
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, message);
    // Inside [MessageBubble]: time pill on uncaptioned media.
    final timeChip = ismChatOnMediaTimeChip(context);
    return Material(
      color: Colors.transparent,
      child: BlurFilter(
        isBlured: data?.shouldBlured ?? false,
        sigmaX: data?.sigmaX ?? 10,
        sigmaY: data?.sigmaY ?? 10,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Caption width is capped at the rendered image width.
            IsmChatMediaCaptionLayout(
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
                child: Stack(
                  children: [
                    Container(
                      constraints: BoxConstraints(
                        maxWidth: maxWidth,
                        maxHeight: maxHeight,
                      ),
                      child: _MessageMediaImage(
                        message: message,
                        isSticker: isSticker,
                        isGif: isGif,
                        maxWidth: maxWidth,
                        maxHeight: maxHeight,
                      ),
                    ),
                    if (timeChip != null) timeChip,
                  ],
                ),
              ),
              caption: (!isGif &&
                      !isSticker &&
                      ismChatShowsMediaCaption(message))
                  ? Padding(
                      padding: IsmChatDimens.edgeInsetsTop5,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final caption = message.attachmentDisplayCaption;
                          final textSpan = TextSpan(
                            style: message.style,
                            children: IsmChatMentionRichText.measurementSpans(
                              caption,
                              message.style,
                              message.mentionListForBody(caption),
                            ),
                          );
                          final textPainter = TextPainter(
                            text: textSpan,
                            maxLines: _isExpandedNotifier.value ? null : 3,
                            textDirection: TextDirection.ltr,
                          )..layout(
                              maxWidth: constraints.maxWidth > 0
                                  ? constraints.maxWidth
                                  : MediaQuery.sizeOf(context).width * 0.7);

                          final didOverflow = textPainter.didExceedMaxLines;

                          return ValueListenableBuilder<bool>(
                            valueListenable: _isExpandedNotifier,
                            builder: (context, isExpanded, _) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                IsmChatMentionRichText(
                                  body: caption,
                                  searchHighlight: true,
                                  style: message.style,
                                  message: message,
                                  textAlign: TextAlign.start,
                                  overflow: isExpanded
                                      ? TextOverflow.visible
                                      : TextOverflow.ellipsis,
                                  maxLines: isExpanded ? null : 3,
                                  // Room for the bubble's time on the last line.
                                  trailingSpan:
                                      ismChatInlineTimeSpacer(context),
                                ),
                                if (!isExpanded && didOverflow)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton(
                                      style: TextButton.styleFrom(
                                        padding: IsmChatDimens.edgeInsets0,
                                        minimumSize: const Size(0, 0),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () {
                                        _isExpandedNotifier.value = true;
                                      },
                                      child: Text(
                                        'Show more',
                                        style: message.readTextStyle,
                                      ),
                                    ),
                                  ),
                                if (isExpanded)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton(
                                      style: TextButton.styleFrom(
                                        padding: IsmChatDimens.edgeInsets0,
                                        minimumSize: const Size(0, 0),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () {
                                        _isExpandedNotifier.value = false;
                                      },
                                      child: Text(
                                        'Show less',
                                        style: message.readTextStyle,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    )
                  : null,
            ),
            if (message.isUploading == true)
              Center(
                child: IsmChatUploadIndicator(
                  sentAt: message.sentAt,
                  // Until bytes move: a spinner only while there is no preview.
                  fallback: _MessageMediaImage.hasDisplayableMedia(message)
                      ? const SizedBox.shrink()
                      : SizedBox(
                          width: 30,
                          height: 30,
                          child: IsmChatUtility.circularProgressBar(
                            IsmChatColors.blackColor,
                            IsmChatColors.whiteColor,
                          ),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MessageMediaImage extends StatefulWidget {
  const _MessageMediaImage({
    required this.message,
    required this.isSticker,
    required this.isGif,
    required this.maxWidth,
    required this.maxHeight,
  });

  final IsmChatMessageModel message;
  final bool isSticker;
  final bool isGif;
  final double maxWidth;
  final double maxHeight;

  @override
  State<_MessageMediaImage> createState() => _MessageMediaImageState();

  static bool hasDisplayableMedia(IsmChatMessageModel message) {
    final attachment = message.attachments?.firstOrNull;
    if (attachment == null) {
      return false;
    }
    final mediaUrl = attachment.mediaUrl ?? '';
    if (mediaUrl.isValidUrl) {
      return true;
    }
    if (attachment.bytes != null && attachment.bytes!.isNotEmpty) {
      return true;
    }
    if (!kIsWeb && mediaUrl.isNotEmpty && File(mediaUrl).existsSync()) {
      return true;
    }
    if (kIsWeb && mediaUrl.isNotEmpty && IsmChatLocalBytesCache.decode(mediaUrl).isNotEmpty) {
      return true;
    }
    return false;
  }
}

/// Decode width for the network aspect-ratio probe (height follows the
/// image's own ratio).
const int _aspectProbeWidth = 256;

class _MessageMediaImageState extends State<_MessageMediaImage> {
  double? _aspectRatio;
  ImageStream? _imageStream;
  ImageStreamListener? _imageStreamListener;

  IsmChatMessageModel get message => widget.message;
  bool get isSticker => widget.isSticker;
  bool get isGif => widget.isGif;
  double get maxWidth => widget.maxWidth;
  double get maxHeight => widget.maxHeight;

  /// Media source the aspect ratio is being resolved for, so parent rebuilds
  /// do not start the same decode again.
  String? _aspectSource;

  // Metadata only here: build, initState and didUpdateWidget used to decode
  // the image synchronously (pure-Dart full decode after a sync file read)
  // whenever width/height were missing, on every rebuild. The async
  // resolution below fills [_aspectRatio] once instead.
  double? _layoutAspectRatio(AttachmentModel? attachment) =>
      _aspectRatio ?? attachment?.mediaAspectRatio;

  @override
  void initState() {
    super.initState();
    final attachment = message.attachments?.firstOrNull;
    _aspectRatio = attachment?.mediaAspectRatio ?? _measuredRatio(attachment);
    if (_aspectRatio == null && !isSticker) {
      _scheduleAspectRatioResolution(attachment);
    }
  }

  @override
  void didUpdateWidget(covariant _MessageMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_aspectRatio != null) {
      return;
    }
    final attachment = message.attachments?.firstOrNull;
    final fromMeta =
        attachment?.mediaAspectRatio ?? _measuredRatio(attachment);
    if (fromMeta != null) {
      _stopNetworkAspectListen();
      setState(() => _aspectRatio = fromMeta);
      return;
    }
    if (!isSticker) {
      _scheduleAspectRatioResolution(attachment);
    }
  }

  /// Ratio an earlier copy of this bubble already measured (see
  /// [IsmChatMediaAspectRatioCache]): the long-press Hero/focus-menu copies
  /// then start at the list's size and decode width instead of flickering.
  static double? _measuredRatio(AttachmentModel? attachment) =>
      IsmChatMediaAspectRatioCache.lookup(
        bytes: attachment?.bytes,
        source: attachment?.mediaUrl,
      );

  static void _rememberRatio(AttachmentModel? attachment, double ratio) {
    IsmChatMediaAspectRatioCache.store(
      ratio,
      bytes: attachment?.bytes,
      source: attachment?.mediaUrl,
    );
  }

  void _scheduleAspectRatioResolution(AttachmentModel? attachment) {
    final source =
        '${attachment?.mediaUrl ?? ''}|${attachment?.bytes?.length ?? 0}';
    if (source == _aspectSource) return;
    _aspectSource = source;
    final bytes = attachment?.bytes;
    if (bytes != null && bytes.isNotEmpty) {
      unawaited(_decodeAspectFromCodec(bytes, attachment));
      return;
    }
    if (!kIsWeb) {
      final path = attachment?.mediaUrl ?? '';
      if (path.isNotEmpty && !path.isValidUrl) {
        unawaited(_decodeAspectFromLocalFile(path, attachment));
        return;
      }
    }
    final mediaUrl = attachment?.mediaUrl ?? '';
    if (mediaUrl.isValidUrl) {
      _listenNetworkAspectRatio(mediaUrl, attachment);
    }
  }

  Future<void> _decodeAspectFromLocalFile(
    String path,
    AttachmentModel? attachment,
  ) async {
    if (_aspectRatio != null) return;
    try {
      final fileBytes = await File(path).readAsBytes();
      await _decodeAspectFromCodec(fileBytes, attachment);
    } catch (_) {}
  }

  Future<void> _decodeAspectFromCodec(
    Uint8List bytes,
    AttachmentModel? attachment,
  ) async {
    if (_aspectRatio != null) return;
    final ratio =
        await IsmChatImageAttachmentDimensions.aspectRatioFromBytesCodec(bytes);
    if (ratio == null || ratio <= 0) return;
    _rememberRatio(attachment, ratio);
    if (!mounted || _aspectRatio != null) return;
    setState(() => _aspectRatio = ratio);
  }

  @override
  void dispose() {
    _stopNetworkAspectListen();
    super.dispose();
  }

  void _stopNetworkAspectListen() {
    if (_imageStream != null && _imageStreamListener != null) {
      _imageStream!.removeListener(_imageStreamListener!);
    }
    _imageStream = null;
    _imageStreamListener = null;
  }

  void _listenNetworkAspectRatio(String url, AttachmentModel? attachment) {
    if (_aspectRatio != null) return;
    _stopNetworkAspectListen();
    // Only the shape is needed: decode a small copy instead of a second
    // full-resolution image next to the one the bubble displays.
    final provider = ResizeImage(
      CachedNetworkImageProvider(url),
      width: _aspectProbeWidth,
    );
    _imageStream = provider.resolve(const ImageConfiguration());
    _imageStreamListener = ImageStreamListener(
      (ImageInfo info, bool _) {
        if (_aspectRatio != null) {
          _stopNetworkAspectListen();
          return;
        }
        final w = info.image.width;
        final h = info.image.height;
        if (w > 0 && h > 0) {
          _rememberRatio(attachment, w / h);
          if (mounted) setState(() => _aspectRatio = w / h);
        }
        _stopNetworkAspectListen();
      },
      onError: (_, __) => _stopNetworkAspectListen(),
    );
    _imageStream!.addListener(_imageStreamListener!);
  }

  static Widget _loadingPlaceholder(Size size) => ColoredBox(
        color: IsmChatColors.greyColor.applyIsmOpacity(0.12),
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator.adaptive(strokeWidth: 2),
          ),
        ),
      );

  static Widget _placeholderImage({
    required Size size,
    required String? imageUrl,
    required BoxFit fit,
  }) {
    if (imageUrl == null || !imageUrl.isValidUrl) {
      return _loadingPlaceholder(size);
    }
    // Fill the reserved frame so still → animated swap never changes layout.
    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: fit,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      width: size.width,
      height: size.height,
      memCacheWidth: size.width.round(),
      memCacheHeight: size.height.round(),
      placeholder: (_, __) => _loadingPlaceholder(size),
      errorWidget: (_, __, ___) => _loadingPlaceholder(size),
    );
  }

  @override
  Widget build(BuildContext context) {
    final attachment = message.attachments?.firstOrNull;
    final mediaUrl = attachment?.mediaUrl ?? '';
    final bytes = attachment?.bytes;
    final hasNetworkUrl = mediaUrl.isValidUrl;
    final hasBytes = bytes != null && bytes.isNotEmpty;
    final hasLocalFile = !kIsWeb &&
        !hasNetworkUrl &&
        mediaUrl.isNotEmpty &&
        File(mediaUrl).existsSync();
    // Cover: the mobile frame clamps extreme ratios, so the image is
    // center-cropped into it (WhatsApp-style) instead of letterboxed.
    final fit = isSticker ? BoxFit.contain : BoxFit.cover;
    final borderRadius = isSticker
        ? BorderRadius.zero
        : BorderRadius.circular(IsmChatDimens.eight);
    final layoutAspect = _layoutAspectRatio(attachment);
    final reservedSize = isSticker
        ? null
        : IsmChatMediaGridLayout.chatMediaFrameSize(
            screenWidth: MediaQuery.sizeOf(context).width,
            isWeb: IsmChatResponsive.isWeb(context),
            aspectRatio: layoutAspect,
          );
    final placeholderUrl = isGif ? _gifPlaceholderUrl(attachment) : null;
    // Decode at display size, not full camera resolution.
    final decodeWidth = IsmChatImageDecodeSize.cover(
      context,
      reservedSize,
      imageAspectRatio: attachment?.mediaAspectRatio ?? _aspectRatio,
    );

    Widget child;
    // Keep local preview while upload finishes — avoids swap to network spinner.
    if (hasBytes) {
      child = Image.memory(
        bytes,
        fit: fit,
        width: reservedSize?.width,
        height: reservedSize?.height,
        cacheWidth: decodeWidth,
        gaplessPlayback: true,
      );
    } else if (hasLocalFile) {
      child = Image.file(
        File(mediaUrl),
        fit: fit,
        width: reservedSize?.width,
        height: reservedSize?.height,
        cacheWidth: decodeWidth,
        gaplessPlayback: true,
      );
    } else if (hasNetworkUrl) {
      child = CachedNetworkImage(
        imageUrl: mediaUrl,
        fit: fit,
        // Zero fade avoids a brief dual-layout during placeholder → image.
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        useOldImageOnUrlChange: true,
        width: reservedSize?.width,
        height: reservedSize?.height,
        // Width only, in physical pixels: the old logical width + height
        // pair was blurry on 2x/3x screens and stretched clamped ratios.
        memCacheWidth: decodeWidth,
        placeholder: (_, __) => _placeholderImage(
          size: reservedSize ?? Size(maxWidth, maxHeight),
          imageUrl: placeholderUrl,
          fit: fit,
        ),
        errorWidget: (_, __, ___) => _mediaError(reservedSize),
      );
    } else if (IsmChatResponsive.isWeb(context) && mediaUrl.isNotEmpty) {
      final webBytes = IsmChatLocalBytesCache.decode(mediaUrl);
      child = webBytes.isEmpty
          ? _mediaError(reservedSize)
          : Image.memory(
              webBytes,
              fit: fit,
              width: reservedSize?.width,
              height: reservedSize?.height,
              gaplessPlayback: true,
            );
    } else {
      child = _mediaError(reservedSize);
    }

    // Hard-lock the frame: StackFit.expand forces the image to the reserved
    // size so Android GIF decode cannot expand intrinsic layout.
    final media = reservedSize != null
        ? SizedBox(
            width: reservedSize.width,
            height: reservedSize.height,
            child: Stack(
              fit: StackFit.expand,
              children: [child],
            ),
          )
        : child;

    return ClipRRect(
      borderRadius: borderRadius,
      child: media,
    );
  }

  /// Prefer still frame while the animated GIF loads (Giphy sends this).
  static String? _gifPlaceholderUrl(AttachmentModel? attachment) {
    if (attachment == null) return null;
    final still = attachment.stillUrl ?? '';
    if (still.isValidUrl) return still;
    final thumb = attachment.thumbnailUrl ?? '';
    if (thumb.isValidUrl) return thumb;
    return null;
  }

  Widget _mediaError(Size? reservedSize) => Container(
        width: reservedSize?.width,
        height: reservedSize?.height,
        alignment: Alignment.center,
        color: IsmChatColors.greyColor.applyIsmOpacity(0.15),
        child: const Icon(Icons.broken_image_outlined),
      );
}
