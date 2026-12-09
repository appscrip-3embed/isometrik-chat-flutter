import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Visual intent of an SDK popup ([IsmChatAlertDialogBox]).
///
/// Drives the icon badge tint and the colour of the action buttons.
enum IsmChatDialogTone {
  /// Plain prompt — accent-coloured actions, no icon by default.
  neutral,

  /// Irreversible / risky action (delete, block, leave, remove).
  destructive,

  /// Something the user should know before continuing (only admin, blocked).
  warning,

  /// Informational confirm or notice (unblock, make admin).
  info,
}

/// Theme for SDK popups ([IsmChatAlertDialogBox], [IsmChatContextWidget.showDialogContext]).
///
/// Omit on [IsmChatThemeData] to use SDK light/dark defaults via [IsmChatThemeResolver].
/// Pass a full instance only when customizing.
///
/// Nullable colour fields fall back to [IsmChatDesignTokens] (which follow
/// [IsmChatThemeData.primaryColor]) so a host only sets what it wants to change.
class IsmChatDialogTheme {
  const IsmChatDialogTheme({
    required this.backgroundColor,
    required this.titleTextStyle,
    required this.contentTextStyle,
    required this.actionTextStyle,
    required this.inputTextStyle,
    required this.inputBorderColor,
    required this.inputFocusedBorderColor,
    required this.barrierColor,
    this.insetPadding,
    this.shape,
    this.accentColor,
    this.destructiveColor,
    this.warningColor,
    this.cancelTextStyle,
    this.buttonRadius,
    this.showIcon,
  });

  factory IsmChatDialogTheme.light() => IsmChatDialogTheme(
        backgroundColor: IsmChatColors.whiteColor,
        titleTextStyle: IsmChatStyles.w600Black16,
        contentTextStyle: IsmChatStyles.w400Grey14,
        actionTextStyle: IsmChatStyles.w400Black14,
        inputTextStyle: IsmChatStyles.w400Black14,
        inputBorderColor: IsmChatColors.greyColorLight,
        inputFocusedBorderColor: IsmChatColors.primaryColorLight,
        barrierColor: Colors.black54,
        insetPadding: IsmChatDimens.edgeInsets16,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(defaultRadius),
        ),
      );

  factory IsmChatDialogTheme.dark() => IsmChatDialogTheme(
        backgroundColor: const Color(0xFF353535),
        titleTextStyle: IsmChatStyles.w600White16,
        contentTextStyle: IsmChatStyles.w400White14.copyWith(
          color: IsmChatColors.greyColorLight,
        ),
        actionTextStyle: IsmChatStyles.w400White14,
        inputTextStyle: IsmChatStyles.w400White14,
        inputBorderColor: IsmChatColors.greyColor,
        inputFocusedBorderColor: IsmChatColors.primaryColorDark,
        barrierColor: Colors.black87,
        insetPadding: IsmChatDimens.edgeInsets16,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(defaultRadius),
        ),
      );

  /// Default popup corner radius.
  static const double defaultRadius = 20;

  /// Default action button corner radius.
  static const double defaultButtonRadius = 14;

  final TextStyle contentTextStyle;
  final TextStyle titleTextStyle;
  final TextStyle actionTextStyle;
  final TextStyle inputTextStyle;
  final Color inputBorderColor;
  final Color inputFocusedBorderColor;
  /// Popup surface. The SDK default popup ignores this and matches the
  /// long-press message menu; a host-supplied theme uses it as-is.
  final Color backgroundColor;
  final Color barrierColor;
  final EdgeInsetsGeometry? insetPadding;
  final ShapeBorder? shape;

  /// Popup colour (icon badge, buttons). Null → [IsmChatDesignTokens.accent],
  /// i.e. the host [IsmChatThemeData.primaryColor].
  final Color? accentColor;

  /// Opt-in colour for destructive popups (delete, block, leave).
  /// Null → same as [accentColor] (primary colour).
  final Color? destructiveColor;

  /// Opt-in colour for warning popups. Null → same as [accentColor].
  final Color? warningColor;

  /// Cancel / dismiss button label. Null → [actionTextStyle] in secondary text colour.
  final TextStyle? cancelTextStyle;

  /// Action button radius. Null → [defaultButtonRadius].
  final double? buttonRadius;

  /// Show the tone icon badge above the title. Null → `false` (no icon).
  final bool? showIcon;
}
