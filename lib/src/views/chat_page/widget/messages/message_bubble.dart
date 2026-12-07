import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/message_frame_cache.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/message_inner_time_metrics.dart';

class MessageBubble extends StatelessWidget {
  MessageBubble({
    super.key,
    IsmChatMessageModel? message,
    this.showMessageInCenter = false,
    this.index,
  })  : _message = message ??
            IsmChatMessageModel(
              body: '',
              sentAt: 0,
              customType: IsmChatCustomMessageType.text,
              sentByMe: true,
            ),
        _globalKey = IsmChatResponsive.isWeb(
                IsmChatConfig.kNavigatorKey.currentContext ??
                    IsmChatConfig.context)
            ? GlobalKey()
            : IsmChatUtility.chatPageController
                .getGlobalKey(message?.sentAt ?? 0);

  final IsmChatMessageModel _message;
  final bool showMessageInCenter;
  final int? index;
  final GlobalKey _globalKey;

  /// Checks if the current message is part of a group of consecutive media messages
  /// Returns the list of grouped messages if this is the first message in the group
  /// Returns null if this message should not show a grid
  List<IsmChatMessageModel>? _getGroupedMediaMessages(
    IsmChatPageController controller,
  ) {
    // Shared per frame: filtering the whole list here for every bubble was
    // O(rows × messages) per update.
    final group =
        IsmChatMessageFrameCache.of(controller.messages).mediaGroupFor(_message);
    return IsmChatMediaGridGrouping.isGridHost(group, _message) ? group : null;
  }

  /// Bubble shape from the self / opponent theme (SDK default otherwise).
  BorderRadius get _bubbleBorderRadius => _message.sentByMe
      ? IsmChatConfig.chatTheme.chatPageTheme?.selfMessageTheme?.borderRadius ??
          BorderRadius.circular(IsmChatDimens.twelve).copyWith(
            bottomRight: Radius.circular(IsmChatDimens.four),
          )
      : IsmChatConfig.chatTheme.chatPageTheme?.opponentMessageTheme
              ?.borderRadius ??
          BorderRadius.circular(IsmChatDimens.twelve).copyWith(
            topLeft: Radius.circular(IsmChatDimens.four),
          );

  bool get _showTimeStatusInner =>
      IsmChatProperties.chatPageProperties.messageStatus
          ?.shouldShowTimeStatusInner ??
      true;

  /// Where this bubble shows its time (see [ismChatBubbleTimePlacement]).
  IsmChatTimePlacement _timePlacement(
    List<IsmChatMessageModel>? groupedMessages,
  ) =>
      showMessageInCenter
          ? IsmChatTimePlacement.strip
          : ismChatBubbleTimePlacement(
              _message,
              groupedMedia: groupedMessages,
            );

  /// Stickers paint time in [IsmChatStickerTimeCapsule] under the art, so they
  /// skip the overlay inset (`bottom: 20`) used by decorated bubbles. Bodies
  /// that reserve / paint the time themselves skip it too.
  EdgeInsets _resolveBubblePadding(
    List<IsmChatMessageModel>? groupedMessages,
    IsmChatTimePlacement placement,
  ) {
    if (_message.isStickerMessage) {
      return IsmChatDimens.edgeInsets0;
    }
    if (placement != IsmChatTimePlacement.strip) {
      return IsmChatPageTheme.resolveBubblePadding(
        custom: IsmChatConfig.chatTheme.chatPageTheme?.messageBubblePadding,
        timeStatusInContent: true,
      );
    }
    final isMultipleMediaGrid = _message.customType ==
            IsmChatCustomMessageType.multipleAttachments &&
        _message.multipleAttachmentLayout == MultipleAttachmentLayout.mediaGrid;
    final isGridMessage = isMultipleMediaGrid ||
        (groupedMessages != null && groupedMessages.isNotEmpty);
    final hasCaption = (groupedMessages != null &&
            groupedMessages.any(
              (msg) => msg.mediaGridCaption.isNotEmpty,
            )) ||
        _message.mediaGridCaption.isNotEmpty;
    return IsmChatPageTheme.resolveBubblePadding(
      custom: IsmChatConfig.chatTheme.chatPageTheme?.messageBubblePadding,
      isMediaGrid: isGridMessage,
      gridHasCaption: hasCaption,
      showTimeStatusInner: _showTimeStatusInner,
    );
  }

  /// Extra top / bottom room so a one-line text ("Hi") isn't a thin bubble.
  ///
  /// Applied outside the bubble's [Stack] so the inline time moves with the
  /// text. A host's `messageBubblePadding` is used as is.
  EdgeInsets? _plainTextShellPadding(IsmChatTimePlacement placement) {
    final isPlainText = placement == IsmChatTimePlacement.inline &&
        !_message.isMultipleAttachmentsMessage &&
        (_message.customType == IsmChatCustomMessageType.text ||
            _message.customType == IsmChatCustomMessageType.bulkAction);
    if (!isPlainText ||
        IsmChatConfig.chatTheme.chatPageTheme?.messageBubblePadding != null) {
      return null;
    }
    return EdgeInsets.symmetric(vertical: IsmChatDimens.five);
  }

  /// Theme / default width limits for the decorated bubble shell.
  ///
  /// Long text and media share one outer max via
  /// [IsmChatMediaGridLayout.chatBubbleShellMaxWidth] (content width +
  /// padding + border). Theme overrides larger than that are clamped so text
  /// cannot outgrow media. Reply and sticker use [minWidth] 0 so short
  /// quotes / sticker + time shrink-wrap; other types keep the theme minimum
  /// (e.g. 25% on mobile in host apps).
  BoxConstraints _messageBubbleConstraints(BuildContext context) {
    if (showMessageInCenter) {
      return BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * .8,
        minWidth: MediaQuery.sizeOf(context).width * .1,
      );
    }

    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWeb = IsmChatResponsive.isWeb(context);
    final padding = IsmChatPageTheme.resolveBubblePadding(
      custom: IsmChatConfig.chatTheme.chatPageTheme?.messageBubblePadding,
    );
    // Border.all(width: 1) insets content on both sides.
    final border = _message.borderColor != null ? 2.0 : 0.0;
    // Same painted max for text and media — content is
    // [chatMediaBubbleMaxWidth], chrome is padding + border.
    final shellMax = IsmChatMediaGridLayout.chatBubbleShellMaxWidth(
      screenWidth,
      isWeb: isWeb,
      horizontalChrome: padding.horizontal + border,
    );

    var base = IsmChatConfig.chatTheme.chatPageTheme?.messageConstraints
            ?.messageConstraints ??
        BoxConstraints(
          maxWidth: shellMax,
          minWidth: isWeb ? screenWidth * .05 : screenWidth * .25,
        );
    // Host theme may set e.g. 80% screen; still match media shell width.
    if (base.maxWidth > shellMax) {
      base = base.copyWith(maxWidth: shellMax);
    }

    if (_message.customType == IsmChatCustomMessageType.reply ||
        _message.isStickerMessage) {
      return base.copyWith(minWidth: 0);
    }
    return base;
  }

  /// Gets the bottom position for time/status indicator
  Widget _buildMessageContent(
    List<IsmChatMessageModel>? groupedMessages,
  ) {
    if (groupedMessages != null && groupedMessages.isNotEmpty) {
      // If we got grouped messages, it means this IS the first message in the group
      // Show grid for the first message
      return IsmChatMediaGridMessage(
        messages: groupedMessages,
        sentByMe: _message.sentByMe,
      );
    }

    // Show normal message wrapper for non-grouped messages
    return IsmChatMessageWrapper(_message);
  }

  /// App-provided widget only — no SDK bubble chrome ([textMessageWithLinkBuilder]).
  Widget _buildCustomLinkBubbleSlot(BuildContext context, Widget custom) {
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, _message);
    return Container(
      key: IsmChatResponsive.isWeb(context) ? _globalKey : null,
      margin: _message.reactions?.isNotEmpty == true && !showMessageInCenter
          ? IsmChatDimens.edgeInsetsB25
          : null,
      alignment:
          _message.sentByMe ? Alignment.centerRight : Alignment.centerLeft,
      constraints: _messageBubbleConstraints(context),
      child: _IsmChatBubbleFlash(
        message: _message,
        borderRadius: _bubbleBorderRadius,
        child: BlurFilter.widget(
          isBlured: data?.shouldBlured ?? false,
          sigmaX: data?.sigmaX ?? 3,
          sigmaY: data?.sigmaY ?? 3,
          child: custom,
        ),
      ),
    );
  }

  /// Sender/forwarded chrome above the message body (group name, forwarded).
  Widget _buildBubbleHeader(IsmChatPageController controller) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: _message.sentByMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!showMessageInCenter &&
              (controller.conversation?.isGroup ?? false) &&
              !_message.sentByMe) ...[
            Padding(
              padding: IsmChatDimens.edgeInsetsL2,
              child: FittedBox(
                child: Builder(builder: (context) {
                  var name = '';
                  if (IsmChatProperties.chatPageProperties.messageSenderName
                          ?.call(
                        context,
                        _message,
                        controller.conversation,
                      ) !=
                      null) {
                    name = IsmChatProperties
                            .chatPageProperties.messageSenderName
                            ?.call(
                          context,
                          _message,
                          controller.conversation,
                        ) ??
                        '';
                  } else {
                    name =
                        '${_message.senderInfo?.metaData?.firstName ?? ''} ${_message.senderInfo?.metaData?.lastName ?? ''}';
                  }
                  return IsmChatProperties
                          .chatPageProperties.messageSenderNameBuilder
                          ?.call(
                        context,
                        _message,
                        controller.conversation,
                      ) ??
                      _SenderNameTapTarget(
                        controller: controller,
                        message: _message,
                        child: Text(
                          name.trim().isNotEmpty
                              ? name
                              : _message.senderInfo?.userName ?? '',
                          style: _message.senderNameTextStyle,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          textAlign: _message.sentByMe
                              ? TextAlign.end
                              : TextAlign.start,
                          maxLines: 1,
                        ),
                      );
                }),
              ),
            ),
          ],
          if (_message.messageType == IsmChatMessageType.forward) ...[
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.shortcut_outlined,
                  color: _message.forwardedIconColor,
                  size: IsmChatDimens.fifteen,
                ),
                Text(
                  IsmChatStrings.forwarded,
                  style: _message.forwardedTextStyle,
                ),
              ],
            )
          ],
        ],
      );

  /// Stickers skip [SingleChildScrollView] — a vertical scroll view expands to
  /// the bubble [maxWidth], which puts sent stickers left of a right-pinned
  /// time capsule. Shrink-wrap so sticker + capsule stack (end for sent).
  Widget _buildStickerBubbleBody(
    BuildContext context,
    IsmChatPageController controller,
  ) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: _message.sentByMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          _buildBubbleHeader(controller),
          _buildMessageContent(_getGroupedMediaMessages(controller)),
          if (!showMessageInCenter && _showTimeStatusInner) ...[
            IsmChatDimens.boxHeight4,
            IgnorePointer(
              child: IsmChatStickerTimeCapsule(message: _message),
            ),
          ],
        ],
      );

  Widget _buildStandardDecoratedBubble(
    BuildContext context,
    IsmChatPageController controller,
  ) {
    if (_message.isStickerMessage) {
      // No SingleChildScrollView / Stack: those expand to bubble maxWidth and
      // leave a sent sticker left of a right-pinned capsule. Shrink-wrap with
      // CrossAxisAlignment.end so sticker stacks above the time on the right.
      return Container(
        key: IsmChatResponsive.isWeb(context) ? _globalKey : null,
        margin: _message.reactions?.isNotEmpty == true && !showMessageInCenter
            ? IsmChatDimens.edgeInsetsB25
            : null,
        constraints: _messageBubbleConstraints(context),
        child: _IsmChatBubbleFlash(
          message: _message,
          borderRadius: BorderRadius.circular(IsmChatDimens.twelve),
          child: _buildStickerBubbleBody(context, controller),
        ),
      );
    }

    final groupedMessages = _getGroupedMediaMessages(controller);
    final placement = _timePlacement(groupedMessages);
    final showTime = !showMessageInCenter && _showTimeStatusInner;

    // Shell padding sits inside the flash so the tint fills the whole bubble
    // background; the flash paints under the content, never over the text.
    final content = Padding(
      padding: (showMessageInCenter
              ? IsmChatDimens.edgeInsets4
              : _plainTextShellPadding(placement)) ??
          EdgeInsets.zero,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          SingleChildScrollView(
            padding: !showMessageInCenter
                ? _resolveBubblePadding(groupedMessages, placement)
                : IsmChatDimens.edgeInsets0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildBubbleHeader(controller),
                IsmChatBubbleScope(
                  message: _message,
                  timePlacement: placement,
                  showTime: showTime,
                  child: _buildMessageContent(groupedMessages),
                ),
                // Width floor so the bottom-right time / "edited" row is not
                // painted outside the bubble (see [ismChatInnerTimeStatusMinWidth]).
                // Other placements carry the width in the body (inline
                // spacer, media, contact).
                if (showTime && placement == IsmChatTimePlacement.strip)
                  SizedBox(
                    width: ismChatInnerTimeStatusMinWidth(context, _message),
                    height: 0,
                  ),
              ],
            ),
          ),
          if (showTime &&
              (placement == IsmChatTimePlacement.strip ||
                  placement == IsmChatTimePlacement.inline)) ...[
            Positioned(
              bottom: IsmChatDimens.four,
              right: IsmChatDimens.ten,
              child: IgnorePointer(
                child: Material(
                  color: Colors.transparent,
                  child: IsmChatMessageTimeStatusRow(message: _message),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return Container(
      key: IsmChatResponsive.isWeb(context) ? _globalKey : null,
      margin: _message.reactions?.isNotEmpty == true && !showMessageInCenter
          ? IsmChatDimens.edgeInsetsB25
          : null,
      constraints: _messageBubbleConstraints(context),
      decoration: showMessageInCenter
          ? null
          : BoxDecoration(
              color: _message.backgroundColor,
              gradient: _message.gradient,
              border: _message.borderColor != null
                  ? Border.all(color: _message.borderColor!)
                  : null,
              borderRadius: _bubbleBorderRadius,
            ),
      child: showMessageInCenter
          ? content
          : _IsmChatBubbleFlash(
              message: _message,
              borderRadius: _bubbleBorderRadius,
              surfaceColor: _message.backgroundColor,
              child: content,
            ),
    );
  }

  @override
  Widget build(BuildContext context) => GetBuilder<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) {
          final customLinkBubble = _message.buildCustomLinkBubble(context);
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (_message.sentByMe &&
                  IsmChatResponsive.isWeb(context) &&
                  !showMessageInCenter &&
                  (IsmChatProperties.chatPageProperties.shouldShowHoverHold
                          ?.call(context, controller.conversation, _message) ??
                      true)) ...[
                _OnMessageHoverWeb(
                  controller: controller,
                  globalKey: _globalKey,
                  index: index ?? 0,
                  message: _message,
                ),
                IsmChatDimens.boxWidth8,
              ],
              if (customLinkBubble != null)
                _buildCustomLinkBubbleSlot(context, customLinkBubble)
              else
                _buildStandardDecoratedBubble(context, controller),
              if (!_message.sentByMe &&
                  IsmChatResponsive.isWeb(context) &&
                  !showMessageInCenter &&
                  (IsmChatProperties.chatPageProperties.shouldShowHoverHold
                          ?.call(context, controller.conversation, _message) ??
                      true)) ...[
                IsmChatDimens.boxWidth8,
                _OnMessageHoverWeb(
                  controller: controller,
                  globalKey: _globalKey,
                  index: index ?? 0,
                  message: _message,
                )
              ],
            ],
          );
        },
      );
}

/// Tints the bubble while it is [IsmChatPageController.flashedMessageId]
/// (WhatsApp-style "jumped here" flash after tapping a reply quote). Painted
/// over the bubble color but under [child], so text stays crisp and layout
/// never changes.
class _IsmChatBubbleFlash extends StatelessWidget {
  const _IsmChatBubbleFlash({
    required this.message,
    required this.borderRadius,
    required this.child,
    this.surfaceColor,
  });

  final IsmChatMessageModel message;
  final BorderRadius borderRadius;
  final Widget child;

  /// Color the tint sits on (the bubble fill). Null → the chat page canvas
  /// (stickers / host link bubbles have no SDK fill).
  final Color? surfaceColor;

  static const Duration _fade = Duration(milliseconds: 250);

  @override
  Widget build(BuildContext context) {
    final id = message.messageId ?? '';
    if (id.isEmpty || !IsmChatUtility.chatPageControllerRegistered) {
      return child;
    }
    final controller = IsmChatUtility.chatPageController;
    return Obx(() {
      final active = controller.flashedMessageId == id;
      final theme = IsmChatConfig.chatTheme.chatPageTheme;
      // Neutral shade, not the brand color: sent bubbles are usually filled
      // with the primary color, so a primary tint would be invisible. Like
      // WhatsApp, darken light bubbles and lighten dark ones.
      final surface = surfaceColor ??
          (IsmChatDesignTokens.of(context).isDark
              ? IsmChatColors.blackColor
              : IsmChatColors.whiteColor);
      final isLightSurface =
          ThemeData.estimateBrightnessForColor(surface) == Brightness.light;
      final tint = theme?.messageFlashColor ??
          (isLightSurface
              ? IsmChatColors.blackColor.applyIsmOpacity(.18)
              : IsmChatColors.whiteColor.applyIsmOpacity(.22));
      return AnimatedContainer(
        duration: _fade,
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: active ? tint : tint.withAlpha(0),
          borderRadius: borderRadius,
        ),
        child: child,
      );
    });
  }
}

class _OnMessageHoverWeb extends StatelessWidget {
  const _OnMessageHoverWeb({
    required this.controller,
    required this.message,
    required this.index,
    required this.globalKey,
  });

  final IsmChatPageController controller;
  final IsmChatMessageModel message;
  final int index;
  final GlobalKey globalKey;

  @override
  Widget build(BuildContext context) => Obx(
        () => (controller.onMessageHoverIndex == index &&
                    IsmChatResponsive.isWeb(context)) &&
                message.customType !=
                    IsmChatCustomMessageType.deletedForEveryone
            ? IsmChatTapHandler(
                onTap: () {
                  if (controller.holdController?.isCompleted == true &&
                      controller.messageHoldOverlayEntry != null) {
                    controller.closeOverlay();
                  } else {
                    if (!(controller.conversation?.isChattingAllowed == true)) {
                      controller.showDialogCheckBlockUnBlock();
                    } else {
                      controller.holdController?.forward();
                      controller.showOverlayWeb(
                        globalKey.currentContext ?? context,
                        message,
                        controller.holdAnimation!,
                      );
                    }
                  }
                },
                child: Container(
                  padding: IsmChatConfig.chatTheme.chatPageTheme
                          ?.messageHoverTheme?.padding ??
                      IsmChatDimens.edgeInsets5,
                  decoration: BoxDecoration(
                    color: IsmChatConfig.chatTheme.chatPageTheme
                            ?.messageHoverTheme?.backgroundColor ??
                        message.backgroundColor,
                    borderRadius: IsmChatConfig.chatTheme.chatPageTheme
                            ?.messageHoverTheme?.borderRadius ??
                        BorderRadius.circular(IsmChatDimens.fifty),
                  ),
                  child: Icon(
                    Icons.expand_more_rounded,
                    color: IsmChatConfig.chatTheme.chatPageTheme
                            ?.messageHoverTheme?.iconColor ??
                        message.textColor,
                    size: IsmChatConfig.chatTheme.chatPageTheme
                            ?.messageHoverTheme?.iconSize ??
                        IsmChatDimens.twenty,
                  ),
                ))
            : IsmChatDimens.box0,
      );
}

/// Opens the sender's profile sheet when the default group sender name in a
/// bubble is tapped.
class _SenderNameTapTarget extends StatelessWidget {
  const _SenderNameTapTarget({
    required this.controller,
    required this.message,
    required this.child,
  });

  final IsmChatPageController controller;
  final IsmChatMessageModel message;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sender = message.senderInfo;
    if (sender == null) return child;
    return IsmChatTapHandler(
      onTap: () => controller.showUserProfileSheet(
        sender,
        sourceMessage: message,
      ),
      child: child,
    );
  }
}
