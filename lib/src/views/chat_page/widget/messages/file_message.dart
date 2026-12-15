import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/local_bytes_cache.dart';

/// Document bubble, WhatsApp-style: a preview on top, then a row with the
/// type icon, the file name and `size • TYPE`.
///
/// PDF: the preview is the `thumbnailUrl` image (page 1), cropped to the top
/// of the page. Plain text: its first lines. Word and Excel: no preview, only
/// the row. If the thumbnail cannot be loaded (e.g. 403 when the object is
/// missing from storage) the preview collapses and the row stays.
///
/// Colors come from the bubble theme: the card fill is
/// `message.fileAttachmentInsetColor` and the text uses
/// `message.fileAttachmentNameStyle` / `message.fileAttachmentMetaStyle`.
class IsmChatFileMessage extends StatelessWidget {
  const IsmChatFileMessage(this.message, {super.key});

  final IsmChatMessageModel message;

  /// Preview width / height. Shows the top of page 1, like WhatsApp.
  static const double previewAspectRatio = 2.4;

  @override
  Widget build(BuildContext context) {
    final attachment = message.attachments?.firstOrNull;
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, message);
    final preview = _buildPreview(attachment);
    // Same width cap as image bubbles. Inside a narrower parent (reply,
    // multi-attachment, thread panel) the card takes the parent's width.
    final maxWidth = IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
      MediaQuery.sizeOf(context).width,
      isWeb: IsmChatResponsive.isWeb(context),
    );
    return BlurFilter.widget(
      isBlured: data?.shouldBlured ?? false,
      sigmaX: data?.sigmaX ?? 3,
      sigmaY: data?.sigmaY ?? 3,
      child: IsmChatTapHandler(
        onTap: () {
          if (IsmChatUtility.chatPageControllerRegistered) {
            IsmChatUtility.chatPageController.tapForMediaPreview(message);
          }
        },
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
            child: ClipRRect(
              borderRadius: BorderRadius.circular(IsmChatDimens.eight),
              child: ColoredBox(
                color: message.fileAttachmentInsetColor,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (preview != null) preview,
                    _DocumentInfoRow(message: message, attachment: attachment),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _buildPreview(AttachmentModel? attachment) {
    switch (IsmChatDocumentIcon.kindFor(attachment)) {
      case IsmChatDocumentKind.word:
      case IsmChatDocumentKind.excel:
        // The JPEG in thumbnailUrl is only a type badge for the API; the row
        // already shows the icon.
        return null;
      case IsmChatDocumentKind.text:
        return AspectRatio(
          aspectRatio: previewAspectRatio,
          child: _TxtFilePreview(attachment: attachment),
        );
      case IsmChatDocumentKind.pdf:
        break;
    }
    // Older web messages stored the PDF URL in thumbnailUrl, so there is no
    // image to show: draw page 1 from the PDF.
    if (IsmChatPdfThumbnail.shouldRenderPage(attachment)) {
      return AspectRatio(
        aspectRatio: previewAspectRatio,
        child: IsmChatPdfThumbnail(pdfUrl: attachment?.mediaUrl ?? ''),
      );
    }
    final image = _thumbnailImage(attachment);
    if (image == null) return null;
    return _DocumentThumbnail(image: image);
  }

  /// Network thumbnail once uploaded; while uploading, the page rendered at
  /// pick time, stored as `Uint8List.toString()`.
  ImageProvider? _thumbnailImage(AttachmentModel? attachment) {
    final thumb = (attachment?.thumbnailUrl ?? '').trim();
    if (thumb.isEmpty || thumb == 'null') return null;
    if (thumb.isValidUrl) {
      return _DocumentThumbnail.isDead(thumb) ? null : NetworkImage(thumb);
    }
    final bytes = IsmChatLocalBytesCache.decode(thumb);
    if (bytes.isEmpty) return null;
    return IsmChatUtility.chatPageControllerRegistered
        ? IsmChatUtility.chatPageController.getMemoryImage(
            message.sentAt,
            bytes,
          )
        : MemoryImage(bytes);
  }
}

/// Top of page 1, full card width.
///
/// `gaplessPlayback` keeps the local page on screen while the uploaded URL
/// loads, so the bubble does not flash after sending.
class _DocumentThumbnail extends StatelessWidget {
  const _DocumentThumbnail({required this.image});

  final ImageProvider image;

  /// Thumbnail URLs that answered 4xx (object missing or denied). The image
  /// cache keeps no failures, so without this every rebuild of the bubble
  /// would request the dead URL again.
  static final Set<String> _deadUrls = {};

  static bool isDead(String url) =>
      _deadUrls.contains(Uri.tryParse(url)?.toString() ?? url);

  static void _remember(Object error) {
    if (error is! NetworkImageLoadException) return;
    if (error.statusCode < 400 || error.statusCode >= 500) return;
    if (_deadUrls.length > 200) _deadUrls.remove(_deadUrls.first);
    _deadUrls.add(error.uri.toString());
  }

  @override
  Widget build(BuildContext context) => Image(
        image: image,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        gaplessPlayback: true,
        frameBuilder: (_, child, __, ___) => AspectRatio(
          aspectRatio: IsmChatFileMessage.previewAspectRatio,
          child: child,
        ),
        // Collapse the preview; the name row stays.
        errorBuilder: (_, error, __) {
          _remember(error);
          return const SizedBox.shrink();
        },
      );
}

/// Icon, file name, and `size • TYPE`, like WhatsApp's document footer.
/// Shows a spinner in place of the icon while the file uploads.
class _DocumentInfoRow extends StatelessWidget {
  const _DocumentInfoRow({required this.message, required this.attachment});

  final IsmChatMessageModel message;
  final AttachmentModel? attachment;

  @override
  Widget build(BuildContext context) {
    final meta = _metaLine(attachment);
    return Padding(
      padding: IsmChatDimens.edgeInsets8,
      child: Row(
        children: [
          SizedBox.square(
            dimension: IsmChatDimens.thirtyTwo,
            child: message.isUploading == true
                ? IsmChatUploadIndicator(
                    sentAt: message.sentAt,
                    size: IsmChatDimens.thirtyTwo,
                    color: message.textColor ?? IsmChatColors.whiteColor,
                    background: null,
                    fallback: Padding(
                      padding: EdgeInsets.all(IsmChatDimens.six),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: message.textColor,
                      ),
                    ),
                  )
                : SvgPicture.asset(IsmChatDocumentIcon.assetFor(attachment)),
          ),
          IsmChatDimens.boxWidth8,
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachment?.resolvedFileName(messageBody: message.body) ?? '',
                  style: message.fileAttachmentNameStyle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (meta.isNotEmpty) ...[
                  IsmChatDimens.boxHeight2,
                  Text(
                    meta,
                    style: message.fileAttachmentMetaStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// `186 KB • PDF`. Either part is left out when unknown.
  static String _metaLine(AttachmentModel? attachment) {
    final parts = <String>[];
    final size = attachment?.size ?? 0;
    if (size > 0) {
      parts.add(
        IsmChatUtility.formatBytes(size, size < 1024 * 1024 ? 0 : 1),
      );
    }
    final type = _typeLabel(attachment);
    if (type.isNotEmpty) parts.add(type);
    return parts.join(' • ');
  }

  static String _typeLabel(AttachmentModel? attachment) {
    var extension = (attachment?.extension ?? '').trim();
    if (extension.isEmpty) {
      final name = (attachment?.name ?? '').trim();
      final dot = name.lastIndexOf('.');
      if (dot >= 0 && dot < name.length - 1) {
        extension = name.substring(dot + 1);
      }
    }
    return extension.replaceAll('.', '').toUpperCase();
  }
}

/// First chunk of a plain-text file for the bubble preview (not the API JPG).
class _TxtFilePreview extends StatefulWidget {
  const _TxtFilePreview({
    required this.attachment,
  });

  final AttachmentModel? attachment;

  @override
  State<_TxtFilePreview> createState() => _TxtFilePreviewState();
}

class _TxtFilePreviewState extends State<_TxtFilePreview> {
  static const int _maxChars = 800;

  String? _preview;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _TxtFilePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachment?.mediaUrl != widget.attachment?.mediaUrl) {
      _load();
    }
  }

  Future<void> _load() async {
    final attachment = widget.attachment;
    final media = (attachment?.mediaUrl ?? '').trim();
    if (media.isEmpty) {
      if (mounted) {
        setState(() {
          _loading = false;
          _preview = '';
        });
      }
      return;
    }

    try {
      Uint8List bytes;
      if (media.isValidUrl) {
        bytes = await IsmChatUtility.getUint8ListFromUrl(media);
      } else if (!kIsWeb) {
        bytes = await File(media).readAsBytes();
      } else {
        bytes = IsmChatLocalBytesCache.decode(media);
      }

      final raw = utf8.decode(bytes, allowMalformed: true);
      var text =
          raw.replaceAll('\u0000', '').replaceAll(RegExp(r'\r\n?'), '\n');
      if (text.length > _maxChars) {
        text = '${text.substring(0, _maxChars).trim()}…';
      }

      if (mounted) {
        setState(() {
          _preview = text;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _preview = null;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const ColoredBox(
        color: Color(0xFFF4F6F8),
        child: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_preview == null || _preview!.isEmpty) {
      return SizedBox.expand(
        child: ColoredBox(
          color: const Color(0xFFF4F6F8),
          child: Center(
            child: SvgPicture.asset(
              IsmChatAssets.txtSvg,
              height: IsmChatDimens.fortyEight,
              width: IsmChatDimens.fortyEight,
            ),
          ),
        ),
      );
    }
    return ColoredBox(
      color: const Color(0xFFF4F6F8),
      child: Padding(
        padding: IsmChatDimens.edgeInsets8,
        child: Align(
          alignment: Alignment.topLeft,
          child: SingleChildScrollView(
            child: SelectableText(
              _preview!,
              style: TextStyle(
                fontSize: IsmChatDimens.twelve,
                height: 1.35,
                color: const Color(0xFF2C2C2C),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
