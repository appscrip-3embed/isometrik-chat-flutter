import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatConversationCard extends StatefulWidget {
  const IsmChatConversationCard(
    this.conversation, {
    this.profileImageBuilder,
    this.nameBuilder,
    this.subtitleBuilder,
    this.onTap,
    this.onLongPress,
    this.name,
    this.profileImageUrl,
    this.subtitle,
    this.trailingBuilder,
    this.trailing,
    this.isShowBackgroundColor,
    this.onProfileTap,
    this.canShowStack,
    super.key,
  });

  final IsmChatConversationModel conversation;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final ConversationWidgetCallback? profileImageBuilder;
  final ConversationStringCallback? profileImageUrl;
  final ConversationWidgetCallback? nameBuilder;
  final ConversationStringCallback? name;
  final ConversationWidgetCallback? subtitleBuilder;
  final ConversationStringCallback? subtitle;
  final ConversationWidgetCallback? trailingBuilder;
  final ConversationStringCallback? trailing;
  final bool? isShowBackgroundColor;
  final ConversationVoidCallback? onProfileTap;
  final bool? canShowStack;

  @override
  State<IsmChatConversationCard> createState() =>
      _IsmChatConversationCardState();
}

class _IsmChatConversationCardState extends State<IsmChatConversationCard>
    with AutomaticKeepAliveClientMixin {
  /// Off: the card holds no state worth keeping. Kept alive, every row ever
  /// scrolled past stayed in memory with its slidable controller and typing
  /// listener, so a long chat list grew without bound. Avatars come back
  /// from the image cache.
  @override
  bool get wantKeepAlive => false;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return IsmChatTapHandler(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: IsmChatResponsive.isWeb(context)
              ? IsmChatUtility.conversationController.currentConversationId ==
                      widget.conversation.conversationId
                  ? IsmChatConfig
                          .chatTheme.chatListCardThemData?.backgroundColor ??
                      IsmChatConfig.chatTheme.primaryColor?.applyIsmOpacity(.2)
                  : null
              : null,
        ),
        padding: IsmChatDimens.edgeInsets15,
        width: IsmChatDimens.percentWidth(1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              alignment: widget.conversation.conversationType ==
                      IsmChatConversationType.open
                  ? null
                  : Alignment.centerRight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (widget.conversation.conversationType ==
                      IsmChatConversationType.open) ...[
                    Container(
                      decoration: BoxDecoration(
                        color: IsmChatColors.greyColorLight.applyIsmOpacity(.4),
                        border: Border.all(
                          color: IsmChatColors.whiteColor,
                          width: IsmChatDimens.two,
                        ),
                        borderRadius: BorderRadius.circular(
                          IsmChatDimens.fifty,
                        ),
                      ),
                      height: IsmChatDimens.fifty,
                      width: IsmChatDimens.fifty,
                    ),
                  ] else ...[
                    IsmChatTapHandler(
                      onTap: widget.onProfileTap != null
                          ? () {
                              widget.onProfileTap
                                  ?.call(context, widget.conversation);
                            }
                          : null,
                      child: widget.profileImageBuilder?.call(
                              context,
                              widget.conversation,
                              widget.conversation.profileUrl) ??
                          IsmChatImage.profile(
                            widget.profileImageUrl?.call(
                                    context,
                                    widget.conversation,
                                    widget.conversation.profileUrl) ??
                                widget.conversation.profileUrl,
                            name: widget.conversation.chatName,
                          ),
                    ),
                  ],
                  if (widget.conversation.conversationType ==
                          IsmChatConversationType.open &&
                      (widget.canShowStack ?? true)) ...[
                    Positioned(
                      left: IsmChatDimens.seven,
                      child: Container(
                        decoration: BoxDecoration(
                          color:
                              IsmChatColors.greyColorLight.applyIsmOpacity(.4),
                          border: Border.all(
                            color: IsmChatColors.whiteColor,
                            width: IsmChatDimens.two,
                          ),
                          borderRadius: BorderRadius.circular(
                            IsmChatDimens.fifty,
                          ),
                        ),
                        height: IsmChatDimens.fifty,
                        width: IsmChatDimens.fifty,
                      ),
                    ),
                    Positioned(
                      top: IsmChatDimens.two,
                      left: IsmChatDimens.forteen,
                      child: widget.profileImageBuilder?.call(
                              context,
                              widget.conversation,
                              widget.conversation.profileUrl) ??
                          IsmChatImage.profile(
                            widget.profileImageUrl?.call(
                                    context,
                                    widget.conversation,
                                    widget.conversation.profileUrl) ??
                                widget.conversation.profileUrl,
                            name: widget.conversation.chatName,
                            dimensions: IsmChatDimens.fortyFive,
                          ),
                    ),
                  ],
                  if (widget.conversation.conversationType ==
                          IsmChatConversationType.public &&
                      (widget.canShowStack ?? true)) ...[
                    Positioned(
                        bottom: IsmChatDimens.zero,
                        right: IsmChatDimens.zero,
                        child: SvgPicture.asset(IsmChatAssets.publicGroupSvg))
                  ]
                ],
              ),
            ),
            IsmChatDimens.boxWidth12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: widget.nameBuilder?.call(
                            context,
                            widget.conversation,
                            widget.conversation.chatName) ??
                        Text(
                          widget.name?.call(context, widget.conversation,
                                  widget.conversation.chatName) ??
                              widget.conversation.chatName,
                          style: IsmChatConfig.chatTheme.chatListCardThemData
                                  ?.titleTextStyle ??
                              IsmChatStyles.w600Black14,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                  ),
                  IsmChatDimens.boxHeight2,
                  // Host apps often set [subtitleBuilder] (e.g. custom call
                  // subtitles). That path used to skip every Rx read and GetX
                  // threw "improper use of a GetX" — always touch drafts first.
                  Obx(() {
                    if (IsmChatUtility.conversationControllerRegistered) {
                      IsmChatUtility
                          .conversationController.conversationDrafts.length;
                    }
                    final draft = _visibleDraft;
                    return draft != null
                        ? _draftSubtitle(draft)
                        : _lastMessageSubtitle(context);
                  }),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                widget.trailingBuilder?.call(
                      context,
                      widget.conversation,
                      widget.conversation.lastMessageDetails?.sentAt
                              .toLastMessageTimeString ??
                          '',
                    ) ??
                    Text(
                      widget.trailing?.call(
                            context,
                            widget.conversation,
                            widget.conversation.lastMessageDetails?.sentAt
                                    .toLastMessageTimeString ??
                                '',
                          ) ??
                          widget.conversation.lastMessageDetails?.sentAt
                              .toLastMessageTimeString ??
                          '',
                      style: IsmChatConfig.chatTheme.chatListCardThemData
                              ?.trailingTextStyle ??
                          IsmChatStyles.w400Black10,
                    ),
                IsmChatDimens.boxHeight4,
                if (IsmChatConversationPinCoordinator.isPinned(
                  widget.conversation,
                ))
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _pinnedIcon(),
                      if (_hasUnreadBadge) ...[
                        IsmChatDimens.boxWidth4,
                        _unreadBadge(),
                      ],
                    ],
                  )
                else if (_hasUnreadBadge)
                  _unreadBadge(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  bool get _hasUnreadBadge =>
      widget.conversation.unreadMessagesCount != 0 &&
      !widget.conversation.hasCurrentUserLeftGroup;

  Widget _unreadBadge() => FittedBox(
        child: CircleAvatar(
          radius: IsmChatConfig.chatTheme.chatListCardThemData
                  ?.messageCountTheme?.padding ??
              IsmChatDimens.ten,
          backgroundColor: IsmChatConfig
                  .chatTheme.chatListCardThemData?.trailingBackgroundColor ??
              IsmChatConfig.chatTheme.primaryColor ??
              IsmChatColors.whiteColor,
          child: Text(
            (widget.conversation.unreadMessagesCount ?? 0) < 99
                ? widget.conversation.unreadMessagesCount.toString()
                : '99+',
            style: IsmChatConfig.chatTheme.chatListCardThemData
                    ?.messageCountTheme?.textStyle ??
                IsmChatStyles.w700White10,
            textAlign: TextAlign.center,
            maxLines: 1,
          ),
        ),
      );

  Widget _pinnedIcon() {
    final theme = IsmChatConfig.chatTheme.chatListCardThemData;
    return Icon(
      Icons.push_pin_rounded,
      size: theme?.pinnedIconSize ?? IsmChatDimens.forteen,
      color: theme?.pinnedIconColor ??
          theme?.trailingTextStyle?.color ??
          IsmChatColors.greyColor,
      semanticLabel: IsmChatStrings.pinned,
    );
  }

  /// Draft for this chat, unless the host renders its own subtitle or the
  /// chat is the one open beside the list (web).
  IsmChatDraftModel? get _visibleDraft {
    if (widget.subtitleBuilder != null) return null;
    if (!IsmChatUtility.conversationControllerRegistered) return null;
    final controller = IsmChatUtility.conversationController;
    final id = widget.conversation.conversationId ?? '';
    final draft = controller.conversationDrafts[id];
    if (draft == null || draft.isEmpty) return null;
    if (IsmChatResponsive.isWeb(context) &&
        controller.currentConversationId == id) {
      return null;
    }
    return draft;
  }

  Widget _draftSubtitle(IsmChatDraftModel draft) {
    final style =
        IsmChatConfig.chatTheme.chatListCardThemData?.subTitleTextStyle ??
            IsmChatStyles.w400Black12;
    final text = draft.text.trim().isNotEmpty
        ? draft.text.trim().replaceAll(RegExp(r'\s+'), ' ')
        : IsmChatStrings.focusMenuReply;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${IsmChatStrings.draft}: ',
            style: style.copyWith(
              color: IsmChatConfig.chatTheme.primaryColor ??
                  IsmChatColors.greenColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          TextSpan(text: text, style: style),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _lastMessageSubtitle(BuildContext context) {
    if (widget.subtitle != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.conversation.lastMessageDetails?.reactionType?.isEmpty ==
              true) ...[
            if (!(widget.conversation.isGroup ?? false)) ...[
              widget.conversation.readCheck,
            ],
            widget.conversation.sender,
            if (widget.conversation.isGroup ?? false) ...[
              widget.conversation.readCheck,
            ],
            widget.conversation.lastMessageDetails?.icon ?? IsmChatDimens.box0,
            IsmChatDimens.boxWidth4,
          ],
          Flexible(
            child: _lastMessageText(
              widget.subtitle?.call(
                      context,
                      widget.conversation,
                      widget.conversation.lastMessageDetails?.messageBody ??
                          '') ??
                  '',
              _lastMessageStyle,
            ),
          ),
        ],
      );
    }
    return widget.subtitleBuilder?.call(context, widget.conversation,
            widget.conversation.lastMessageDetails?.messageBody ?? '') ??
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.conversation.lastMessageDetails?.reactionType?.isEmpty ==
                true) ...[
              if (!(widget.conversation.isGroup ?? false)) ...[
                widget.conversation.readCheck,
              ],
              widget.conversation.sender,
              if (widget.conversation.isGroup ?? false) ...[
                widget.conversation.readCheck,
              ],
              widget.conversation.lastMessageDetails?.icon ??
                  IsmChatDimens.box0,
              IsmChatDimens.boxWidth4,
            ],
            Flexible(
              child: _lastMessageText(
                widget.conversation.lastMessageDetails?.messageBody ?? '',
                _lastMessageStyle,
              ),
            ),
          ],
        );
  }

  TextStyle get _lastMessageStyle =>
      IsmChatConfig.chatTheme.chatListCardThemData?.subTitleTextStyle ??
      IsmChatStyles.w400Black12.copyWith(
        fontStyle: widget.conversation.lastMessageDetails?.customType ==
                IsmChatCustomMessageType.deletedForEveryone
            ? FontStyle.italic
            : FontStyle.normal,
      );

  /// One-line last-message preview. `@mentions` are bold and keep the
  /// subtitle colour, so the row reads like the bubble without a second hue.
  Widget _lastMessageText(String text, TextStyle style) {
    final segments = _previewMentionSegments(text);
    if (segments == null) {
      return Text(
        text,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    final mentionStyle = style.copyWith(fontWeight: FontWeight.bold);
    return Text.rich(
      TextSpan(
        children: [
          for (final segment in segments)
            TextSpan(
              text: segment.displayText,
              style: _isMentionSegment(segment) ? mentionStyle : null,
            ),
        ],
      ),
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  /// Only this many characters of a body are parsed: the row shows one
  /// ellipsized line, and parsing cost grows with body length.
  static const int _mentionPreviewMaxChars = 300;

  String? _mentionSourceText;
  List<UserDetails>? _mentionSourceUsers;
  List<LocalMentionAndLinkData>? _mentionSegments;

  static bool _isMentionSegment(LocalMentionAndLinkData segment) =>
      segment.isLink && segment.text.startsWith('@');

  /// Segments for [text] when it is the raw last-message body and holds at
  /// least one mention; `null` means render it as plain text.
  ///
  /// Labels the list builds itself ("Image", reactions, deleted, system rows)
  /// and host [IsmChatConversationCard.subtitle] strings that rewrite the body
  /// never equal [LastMessageDetails.body], so they are left untouched.
  List<LocalMentionAndLinkData>? _previewMentionSegments(String text) {
    final details = widget.conversation.lastMessageDetails;
    if (details == null || text != details.body || !text.contains('@')) {
      return null;
    }
    final mentioned = details.mentionedUsers ?? const <UserDetails>[];
    if (text == _mentionSourceText &&
        listEquals(mentioned, _mentionSourceUsers)) {
      return _mentionSegments;
    }

    List<LocalMentionAndLinkData>? result;
    try {
      final source = text.length > _mentionPreviewMaxChars
          ? text.characters.take(_mentionPreviewMaxChars).toString()
          : text;
      // Only this message's mentions: the open chat's members (web) belong to
      // a different conversation and must not drive matching here.
      // In a group a written `@Everyone` is always the Everyone mention (the
      // composer resolves it even when typed), so no flag is needed here.
      final segments = ismChatMentionSegmentsForBody(
        source,
        mentioned,
        authoritativeMentionedUsers: mentioned,
        mentionEveryone: widget.conversation.isGroup ?? false,
      );
      result = segments.any(_isMentionSegment) ? segments : null;
    } catch (e, st) {
      IsmChatLog.error(e, st);
      result = null;
    }
    _mentionSourceText = text;
    _mentionSourceUsers = mentioned;
    _mentionSegments = result;
    return result;
  }
}
