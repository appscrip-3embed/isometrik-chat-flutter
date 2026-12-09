import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/message_inner_time_metrics.dart';

/// Where a chat bubble shows its time + delivery/read row.
///
/// Decided once per bubble by [ismChatBubbleTimePlacement] and handed to the
/// body widgets through [IsmChatBubbleScope], so the bubble padding and the
/// widget that draws the last line always agree.
enum IsmChatTimePlacement {
  /// Bottom-right overlay in a reserved strip under the content.
  strip,

  /// Bottom-right overlay at the end of the last text line; the text reserves
  /// the room with [ismChatInlineTimeSpacer] (WhatsApp-style).
  inline,

  /// Dark pill over the media's bottom-right corner ([IsmChatMediaTimeChip]).
  onMedia,

  /// The content paints the time row itself (contact).
  own,
}

/// Provided by [MessageBubble] around the message body. Absent outside the
/// SDK bubble (thread panel, host usage), where widgets keep their
/// standalone look.
class IsmChatBubbleScope extends InheritedWidget {
  const IsmChatBubbleScope({
    super.key,
    required this.message,
    required this.timePlacement,
    required this.showTime,
    required super.child,
  });

  /// The bubble's message: its time is the one painted.
  final IsmChatMessageModel message;
  final IsmChatTimePlacement timePlacement;

  /// `false` when the inner time/status row is hidden for this bubble.
  final bool showTime;

  /// Doesn't register a dependency: a bubble's scope never changes in place.
  static IsmChatBubbleScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<IsmChatBubbleScope>();

  @override
  bool updateShouldNotify(IsmChatBubbleScope oldWidget) =>
      message != oldWidget.message ||
      timePlacement != oldWidget.timePlacement ||
      showTime != oldWidget.showTime;
}

/// Size to reserve at the end of the last text line, or `null` when this body
/// is not the inline-time owner (outside a bubble, other placement, hidden).
Size? ismChatInlineTimeReserve(BuildContext context) {
  final scope = IsmChatBubbleScope.maybeOf(context);
  if (scope == null ||
      !scope.showTime ||
      scope.timePlacement != IsmChatTimePlacement.inline) {
    return null;
  }
  return ismChatInnerTimeStatusSize(context, scope.message);
}

/// Invisible box the size of the time row, appended to the last text. The
/// bubble's time overlay lands on it: beside the last line when it fits, on
/// its own line when it doesn't.
InlineSpan? ismChatInlineTimeSpacer(BuildContext context) {
  final size = ismChatInlineTimeReserve(context);
  if (size == null) return null;
  return WidgetSpan(
    // Not a baseline alignment: [IntrinsicWidth] needs placeholder intrinsics.
    alignment: PlaceholderAlignment.bottom,
    child: SizedBox.fromSize(size: size),
  );
}

/// Time pill for the media's bottom-right corner; place it in a [Stack] sized
/// to the media. `null` unless this bubble uses [IsmChatTimePlacement.onMedia].
Widget? ismChatOnMediaTimeChip(BuildContext context) {
  final scope = IsmChatBubbleScope.maybeOf(context);
  if (scope == null ||
      !scope.showTime ||
      scope.timePlacement != IsmChatTimePlacement.onMedia) {
    return null;
  }
  return Positioned(
    right: IsmChatDimens.six,
    bottom: IsmChatDimens.six,
    child: IgnorePointer(
      child: IsmChatMediaTimeChip(message: scope.message),
    ),
  );
}

/// Whether an image / video shows its caption (trimmed metadata caption).
bool ismChatShowsMediaCaption(IsmChatMessageModel message) =>
    message.metaData?.caption?.trim().isNotEmpty == true;

/// Whether a media grid shows a caption: the host's (multi-attachment) or any
/// grouped tile's.
bool ismChatMediaGridHasCaption(
  List<IsmChatMessageModel> items, {
  IsmChatMessageModel? host,
}) =>
    host?.mediaGridCaption.isNotEmpty == true ||
    items.any((msg) => msg.mediaGridCaption.isNotEmpty);

/// Message kinds whose body is a media attachment that can be restricted.
///
/// Includes reply/forward: those only carry restricted attachments when the
/// reply/forward itself is a media message (a text reply has no attachments,
/// so `hasRestrictedMedia` stays false and this gate is never hit for it).
bool ismChatIsMediaMessageType(IsmChatCustomMessageType type) =>
    type == IsmChatCustomMessageType.image ||
    type == IsmChatCustomMessageType.video ||
    type == IsmChatCustomMessageType.audio ||
    type == IsmChatCustomMessageType.file ||
    type == IsmChatCustomMessageType.multipleAttachments ||
    type == IsmChatCustomMessageType.reply ||
    type == IsmChatCustomMessageType.forward;

/// Types [IsmChatMessageWrapper] renders with [IsmChatSocialMessage].
const Set<IsmChatCustomMessageType> _socialTypes = {
  IsmChatCustomMessageType.audioCall,
  IsmChatCustomMessageType.videoCall,
  IsmChatCustomMessageType.groupCall,
  IsmChatCustomMessageType.productLink,
  IsmChatCustomMessageType.socialLink,
  IsmChatCustomMessageType.collectionLink,
  IsmChatCustomMessageType.buydirectReq,
  IsmChatCustomMessageType.acceptBuyReq,
  IsmChatCustomMessageType.rejectBuyReq,
  IsmChatCustomMessageType.cancelBuyReq,
  IsmChatCustomMessageType.offerSent,
  IsmChatCustomMessageType.editOffer,
  IsmChatCustomMessageType.cancelOffer,
  IsmChatCustomMessageType.counterOffer,
  IsmChatCustomMessageType.acceptOffer,
  IsmChatCustomMessageType.rejectOffer,
  IsmChatCustomMessageType.dealComplete,
  IsmChatCustomMessageType.cancelDeal,
  IsmChatCustomMessageType.paymentEscrowed,
  IsmChatCustomMessageType.reviewRating,
  IsmChatCustomMessageType.exchangeOfferSent,
  IsmChatCustomMessageType.acceptExchangeOffer,
  IsmChatCustomMessageType.rejectExchangeOffer,
  IsmChatCustomMessageType.counterExchangeOffer,
  IsmChatCustomMessageType.profileLink,
  IsmChatCustomMessageType.livestream,
  IsmChatCustomMessageType.story,
};

/// Single source of truth for where [message]'s bubble shows its time.
///
/// Mirrors the routing in [IsmChatMessageWrapper] / [MessageBubble]: grouped
/// grid, sticker, restricted media, multiple attachments, then by type.
/// Unknown or non-text endings fall back to [IsmChatTimePlacement.strip],
/// which is always safe — leaves only reserve room when told to.
IsmChatTimePlacement ismChatBubbleTimePlacement(
  IsmChatMessageModel message, {
  List<IsmChatMessageModel>? groupedMedia,
}) {
  if (groupedMedia != null && groupedMedia.isNotEmpty) {
    return ismChatMediaGridHasCaption(groupedMedia)
        ? IsmChatTimePlacement.inline
        : IsmChatTimePlacement.onMedia;
  }
  if (message.isStickerMessage) return IsmChatTimePlacement.strip;
  final type = message.customType;
  if (type == null) return IsmChatTimePlacement.strip;
  if (message.hasRestrictedMedia && ismChatIsMediaMessageType(type)) {
    return message.attachmentDisplayCaption.isNotEmpty
        ? IsmChatTimePlacement.inline
        : IsmChatTimePlacement.strip;
  }
  if (message.isMultipleAttachmentsMessage) {
    return _multipleAttachmentsPlacement(message);
  }
  return _placementForType(message, type);
}

IsmChatTimePlacement _placementForType(
  IsmChatMessageModel message,
  IsmChatCustomMessageType type,
) {
  switch (type) {
    case IsmChatCustomMessageType.text:
    case IsmChatCustomMessageType.bulkAction:
      return _textPlacement(message);
    case IsmChatCustomMessageType.image:
      return _imagePlacement(message);
    case IsmChatCustomMessageType.video:
      return ismChatShowsMediaCaption(message)
          ? IsmChatTimePlacement.inline
          : IsmChatTimePlacement.onMedia;
    case IsmChatCustomMessageType.contact:
      return IsmChatTimePlacement.own;
    case IsmChatCustomMessageType.plainText:
      // Caption ends with the inline time spacer; otherwise below the card.
      return message.plainTextCaption.isNotEmpty
          ? IsmChatTimePlacement.inline
          : IsmChatTimePlacement.strip;
    case IsmChatCustomMessageType.deletedForMe:
    case IsmChatCustomMessageType.deletedForEveryone:
    case IsmChatCustomMessageType.forward:
      return IsmChatTimePlacement.inline;
    case IsmChatCustomMessageType.reply:
      return _replyPlacement(message);
    default:
      return _socialTypes.contains(type)
          ? IsmChatTimePlacement.inline
          : IsmChatTimePlacement.strip;
  }
}

/// Emoji-only and link-preview texts end with the big emoji / preview card.
IsmChatTimePlacement _textPlacement(IsmChatMessageModel message) =>
    message.metaData?.isOnelyEmoji == true || message.hasValidWebLink
        ? IsmChatTimePlacement.strip
        : IsmChatTimePlacement.inline;

/// Same gate as [IsmChatImageMessage]: GIFs and stickers never show a caption.
IsmChatTimePlacement _imagePlacement(IsmChatMessageModel message) {
  if (message.isStickerMessage) return IsmChatTimePlacement.strip;
  if (!message.isGifMessage && ismChatShowsMediaCaption(message)) {
    return IsmChatTimePlacement.inline;
  }
  return IsmChatTimePlacement.onMedia;
}

/// Follows [IsmChatMessageWrapperWithMetaData]: the reply's own body renders
/// below the quote with the widget for `replyMessage.forMessageType`.
IsmChatTimePlacement _replyPlacement(IsmChatMessageModel message) {
  final bodyType = message.metaData?.replyMessage?.forMessageType ??
      IsmChatCustomMessageType.text;
  switch (bodyType) {
    case IsmChatCustomMessageType.text:
    case IsmChatCustomMessageType.bulkAction:
      return _textPlacement(message);
    case IsmChatCustomMessageType.image:
      return _imagePlacement(message);
    case IsmChatCustomMessageType.video:
      return ismChatShowsMediaCaption(message)
          ? IsmChatTimePlacement.inline
          : IsmChatTimePlacement.onMedia;
    default:
      return IsmChatTimePlacement.strip;
  }
}

/// Follows [IsmChatMultipleAttachmentsMessage]'s layouts.
IsmChatTimePlacement _multipleAttachmentsPlacement(
  IsmChatMessageModel message,
) {
  final attachments = message.attachments;
  if (attachments == null || attachments.isEmpty) {
    return IsmChatTimePlacement.strip;
  }

  if (attachments.length == 1) {
    final attachment = attachments.first;
    switch (attachment.resolvedMediaType) {
      case IsmChatMediaType.video:
        return ismChatShowsMediaCaption(message)
            ? IsmChatTimePlacement.inline
            : IsmChatTimePlacement.onMedia;
      case IsmChatMediaType.audio:
      case IsmChatMediaType.file:
        return IsmChatTimePlacement.strip;
      default:
        return _imagePlacement(
          message.copyWith(
            attachments: [attachment],
            customType: IsmChatCustomMessageType.image,
          ),
        );
    }
  }

  final hasGrid = attachments.any((a) => a.isGridMediaAttachment);
  final hasAudio =
      attachments.any((a) => a.resolvedMediaType == IsmChatMediaType.audio);
  final hasDocs = attachments.any((a) => a.isDocumentAttachment);

  if (hasGrid && !hasAudio && !hasDocs) {
    return ismChatMediaGridHasCaption(
      message.syntheticMessagesForGrid,
      host: message,
    )
        ? IsmChatTimePlacement.inline
        : IsmChatTimePlacement.onMedia;
  }
  // Mixed with a grid: the caption sits under the grid, mid-bubble.
  if (hasGrid) return IsmChatTimePlacement.strip;
  // Docs only, or audio (+ docs): the caption is the last child.
  return message.multipleAttachmentCaption.isNotEmpty
      ? IsmChatTimePlacement.inline
      : IsmChatTimePlacement.strip;
}
