import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

class IsmChatContactMessage extends StatelessWidget {
  const IsmChatContactMessage(
    this.message, {
    super.key,
  });

  final IsmChatMessageModel message;

  /// Up to three avatars are stacked, each offset by [IsmChatDimens.ten].
  int get _visibleAvatarCount =>
      message.contacts.length <= 3 ? message.contacts.length : 3;

  String get _viewLabel => 'View ${message.contacts.length != 1 ? 'All' : ''}';

  Widget _defaultAvatar(IsmChatContactMetaDatModel data) {
    final hasImage = (data.contactImageUrl?.isNotEmpty ?? false);
    if (hasImage) {
      return IsmChatImage.profile(
        backgroundColor: IsmChatColors.blueColor,
        data.contactImageUrl ?? '',
        name: data.contactName ?? '',
        isNetworkImage: false,
        isBytes: true,
        dimensions: IsmChatDimens.fortyFive,
      );
    }
    return const _NoImageWidget();
  }

  Widget _avatarStack(BuildContext context, {required double width}) =>
      SizedBox(
        width: width,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: List.generate(
            _visibleAvatarCount,
            (index) {
              var data = message.contacts[index];
              final customAvatar = IsmChatProperties
                  .chatPageProperties.contactMessageAvatarBuilder
                  ?.call(context, data);
              final avatar = customAvatar ?? _defaultAvatar(data);
              if (index == 0) {
                return avatar;
              }

              return Positioned(
                left: index * IsmChatDimens.ten,
                child: avatar,
              );
            },
          ).toList().reversed.toList(),
        ),
      );

  Widget _nameText() => Text(
        message.contacts.length == 1
            ? message.contacts.first.contactName ?? ''
            : '${message.contacts.first.contactName} and ${message.contacts.length - 1} other contact',
        style: message.style.copyWith(fontWeight: FontWeight.w600),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );

  /// Flat, WhatsApp-style layout drawn directly on the chat bubble: avatar,
  /// name, chevron, time above a full-width divider, "View" below.
  ///
  /// Width matches document and single-image bubbles via
  /// [IsmChatMediaGridLayout.chatMediaBubbleMaxWidth] (also listed on
  /// [IsmChatMessageModel.isWideMediaBubble] so the parent bubble can grow).
  Widget _buildBubbleLayout(BuildContext context, {required bool showTime}) {
    final textColor = message.textColor ?? message.style.color;
    // Same width cap as [IsmChatFileMessage] / single still image. Inside a
    // narrower parent (reply, thread panel) the card takes the parent's width.
    final maxWidth = IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
      MediaQuery.sizeOf(context).width,
      isWeb: IsmChatResponsive.isWeb(context),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: IsmChatConfig
                      .chatTheme.chatPageTheme?.contactMessagePadding ??
                  EdgeInsets.fromLTRB(
                    IsmChatDimens.six,
                    IsmChatDimens.five,
                    IsmChatDimens.six,
                    0,
                  ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _avatarStack(
                        context,
                        width: IsmChatDimens.fortyFive +
                            IsmChatDimens.ten * (_visibleAvatarCount - 1),
                      ),
                      IsmChatDimens.boxWidth8,
                      Expanded(child: _nameText()),
                      IsmChatDimens.boxWidth4,
                      Icon(
                        Icons.chevron_right_rounded,
                        size: IsmChatDimens.twentyFour,
                        color: textColor?.applyIsmOpacity(.7),
                      ),
                    ],
                  ),
                  if (showTime) ...[
                    IsmChatDimens.boxHeight10,
                    Align(
                      alignment: Alignment.centerRight,
                      child: IgnorePointer(
                        child: IsmChatMessageTimeStatusRow(message: message),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!IsmChatResponsive.isWeb(context)) ...[
              SizedBox(height: IsmChatDimens.six),
              Divider(
                height: 1,
                thickness: 1,
                color: textColor?.applyIsmOpacity(.2),
              ),
              Padding(
                padding: EdgeInsets.only(
                  top: IsmChatDimens.ten,
                  bottom: IsmChatDimens.five,
                ),
                child: Center(
                  child: Text(
                    _viewLabel,
                    style: message.style.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ] else
              IsmChatDimens.boxHeight4,
          ],
        ),
      ),
    );
  }

  /// Standalone tinted card (thread panel, host usage outside the bubble).
  Widget _buildCardLayout(BuildContext context) => Container(
        width: message.contacts.length == 1
            ? IsmChatDimens.oneHundredSeventy
            : null,
        decoration: BoxDecoration(
          color: message.backgroundColor?.applyIsmOpacity(.5),
          borderRadius: BorderRadius.circular(IsmChatDimens.eight),
        ),
        padding: IsmChatConfig.chatTheme.chatPageTheme?.contactMessagePadding ??
            IsmChatDimens.edgeInsets10,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _avatarStack(
                  context,
                  width: message.contacts.length == 1
                      ? IsmChatDimens.fifty
                      : IsmChatDimens.seventy,
                ),
                Flexible(child: _nameText()),
              ],
            ),
            const Divider(
              thickness: 1,
            ),
            if (!IsmChatResponsive.isWeb(context))
              Center(
                child: Text(
                  _viewLabel,
                  style: message.style.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: IsmChatDimens.twelve),
                ),
              )
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, message);
    // Inside [MessageBubble] the contact owns its time row; elsewhere (thread
    // panel, reply body, host usage) it keeps the standalone card.
    final scope = IsmChatBubbleScope.maybeOf(context);
    final inBubble = scope?.timePlacement == IsmChatTimePlacement.own;
    return Material(
      color: Colors.transparent,
      child: BlurFilter.widget(
        isBlured: data?.shouldBlured ?? false,
        sigmaX: data?.sigmaX ?? 3,
        sigmaY: data?.sigmaY ?? 3,
        child: inBubble
            ? _buildBubbleLayout(context, showTime: scope!.showTime)
            : _buildCardLayout(context),
      ),
    );
  }
}

class _NoImageWidget extends StatelessWidget {
  const _NoImageWidget();

  @override
  // Exactly 45×45 like [IsmChatImage.profile]: the avatar stack's width is
  // derived from that size and clips hard, so the ring is painted inside the
  // box (`foregroundDecoration`) instead of padding it out to 47px, which
  // sliced the right edge off the last stacked avatar.
  Widget build(BuildContext context) => Container(
        width: IsmChatDimens.fortyFive,
        height: IsmChatDimens.fortyFive,
        foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.black),
        ),
        child: ClipOval(
          child: Image.asset(
            IsmChatAssets.noImage,
            fit: BoxFit.cover,
          ),
        ),
      );
}
