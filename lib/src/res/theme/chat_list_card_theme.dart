import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatListCardTheme {
  const IsmChatListCardTheme({
    this.trailingBackgroundColor,
    this.trailingTextStyle,
    this.subTitleTextStyle,
    this.subTitleColor,
    this.titleTextStyle,
    this.messageCountTheme,
    this.iconSize,
    this.backgroundColor,
    this.messageStatusTheme,
    this.senderTextStyle,
    this.pinnedIconColor,
    this.pinnedIconSize,
    this.pinActionBackgroundColor,
    this.pinActionForegroundColor,
  });

  IsmChatListCardTheme.light()
      : trailingBackgroundColor = IsmChatColors.backgroundColorDark,
        subTitleColor = IsmChatColors.backgroundColorDark,
        trailingTextStyle = IsmChatStyles.w400Black10,
        subTitleTextStyle = IsmChatStyles.w400Black10,
        titleTextStyle = IsmChatStyles.w600Black12,
        iconSize = 15,
        backgroundColor =
            IsmChatConfig.chatTheme.primaryColor?.applyIsmOpacity(.2),
        messageCountTheme = const MessageCountTheme(),
        senderTextStyle = IsmChatStyles.w400Black12,
        pinnedIconColor = null,
        pinnedIconSize = null,
        pinActionBackgroundColor = null,
        pinActionForegroundColor = null,
        messageStatusTheme = IsmChatMessageStatusTheme(
          readCheckColor: IsmChatColors.blueColor,
          unreadCheckColor: IsmChatColors.greyColor,
          inValidIconColor: IsmChatColors.greyColor,
        );

  IsmChatListCardTheme.dark()
      : trailingBackgroundColor = IsmChatColors.backgroundColorLight,
        subTitleColor = IsmChatColors.backgroundColorLight,
        trailingTextStyle = IsmChatStyles.w400White10,
        subTitleTextStyle = IsmChatStyles.w400Black12,
        senderTextStyle = IsmChatStyles.w400White10,
        titleTextStyle = IsmChatStyles.w600Black12,
        iconSize = 15,
        backgroundColor =
            IsmChatConfig.chatTheme.primaryColor?.applyIsmOpacity(.2),
        messageCountTheme = const MessageCountTheme(),
        pinnedIconColor = null,
        pinnedIconSize = null,
        pinActionBackgroundColor = null,
        pinActionForegroundColor = null,
        messageStatusTheme = IsmChatMessageStatusTheme(
          readCheckColor: IsmChatColors.blueColor,
          unreadCheckColor: IsmChatColors.greyColor,
          inValidIconColor: IsmChatColors.greyColor,
        );

  final Color? trailingBackgroundColor;
  final TextStyle? trailingTextStyle;
  final TextStyle? subTitleTextStyle;
  final TextStyle? senderTextStyle;
  final TextStyle? titleTextStyle;
  final Color? subTitleColor;
  final MessageCountTheme? messageCountTheme;
  final double? iconSize;
  final Color? backgroundColor;
  final IsmChatMessageStatusTheme? messageStatusTheme;

  /// Pin icon on a pinned conversation. Defaults to the [trailingTextStyle]
  /// color, then [IsmChatColors.greyColor].
  final Color? pinnedIconColor;

  /// Size of the pin icon on a pinned conversation. Defaults to 14.
  final double? pinnedIconSize;

  /// Background of the Pin / Unpin swipe action. Defaults to the chat theme's
  /// primary color.
  final Color? pinActionBackgroundColor;

  /// Icon and label color of the Pin / Unpin swipe action. Defaults to black
  /// or white, whichever contrasts with the background.
  final Color? pinActionForegroundColor;
}
