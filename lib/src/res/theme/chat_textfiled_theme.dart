import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/widgets/composer_buttons.dart';

/// Composer / message input styling on [IsmChatPageTheme.textFiledTheme].
///
/// Omit for SDK light/dark defaults via [IsmChatThemeResolver.textFieldFromConfig].
/// Pass only the fields you need to override (e.g. [recordingTimerTextStyle]).
class IsmChatTextFiledTheme {
  const IsmChatTextFiledTheme({
    this.inputTextStyle,
    this.decoration,
    this.backgroundColor,
    this.cursorColor,
    this.textfieldInsets,
    this.attchmentColor,
    this.emojiColor,
    this.borderColor,
    this.hintTextStyle,
    this.recordingTimerTextStyle,
    this.emojiBoardBackgroundColor,
    this.emojiBoardCategoryIconColor,
    this.emojiBoardActionIconColor,
    this.cameraColor,
    this.borderRadius,
    this.borderWidth,
    this.contentPadding,
  });

  factory IsmChatTextFiledTheme.light() {
    final tokens = IsmChatDesignTokens.forBrightness(Brightness.light);
    return IsmChatTextFiledTheme(
      inputTextStyle: IsmChatStyles.w400Black12,
      hintTextStyle: IsmChatStyles.w400Black12.copyWith(
        color: IsmChatColors.greyColor,
      ),
      backgroundColor: IsmChatColors.whiteColor,
      cursorColor: IsmChatColors.primaryColorLight,
      // WhatsApp-style composer: neutral icons, hairline pill border.
      attchmentColor: tokens.textPrimary,
      cameraColor: tokens.textPrimary,
      emojiColor: tokens.textPrimary,
      borderColor: IsmChatComposerMetrics.lightBorderColor,
      borderRadius: IsmChatComposerMetrics.borderRadius,
      contentPadding: IsmChatComposerMetrics.contentPadding,
      recordingTimerTextStyle: IsmChatStyles.w600Black20,
      emojiBoardBackgroundColor: IsmChatColors.whiteColor,
      // Unselected emoji-picker category icons (selected uses primary in picker).
      emojiBoardCategoryIconColor: tokens.textSecondary,
      emojiBoardActionIconColor: IsmChatColors.blackColor,
    );
  }

  factory IsmChatTextFiledTheme.dark() {
    final tokens = IsmChatDesignTokens.forBrightness(Brightness.dark);
    return IsmChatTextFiledTheme(
      inputTextStyle: IsmChatStyles.w400White14,
      hintTextStyle: IsmChatStyles.w400White12.copyWith(
        color: IsmChatColors.greyColorLight,
      ),
      backgroundColor: const Color(0xFF353535),
      cursorColor: IsmChatColors.primaryColorDark,
      // WhatsApp-style composer: neutral icons, hairline pill border.
      attchmentColor: tokens.textPrimary,
      cameraColor: tokens.textPrimary,
      emojiColor: tokens.textPrimary,
      borderColor: tokens.hairline,
      borderRadius: IsmChatComposerMetrics.borderRadius,
      contentPadding: IsmChatComposerMetrics.contentPadding,
      recordingTimerTextStyle: IsmChatStyles.w600White16.copyWith(
        fontSize: IsmChatDimens.twenty,
      ),
      emojiBoardBackgroundColor: const Color(0xFF353535),
      // Unselected emoji-picker category icons (selected uses primary in picker).
      emojiBoardCategoryIconColor: tokens.textSecondary,
      emojiBoardActionIconColor: IsmChatColors.whiteColor,
    );
  }

  final TextStyle? inputTextStyle;
  final TextStyle? hintTextStyle;
  final Decoration? decoration;
  final Color? backgroundColor;
  final Color? cursorColor;
  final EdgeInsetsGeometry? textfieldInsets;

  /// Attachment button (left of the field) icon color.
  final Color? attchmentColor;

  /// Camera button (between the field and the mic) icon color.
  final Color? cameraColor;

  /// Corner radius of the field box. SDK default 16: a pill at one line
  /// (the field is 32 tall), soft corners when it grows.
  final double? borderRadius;

  /// Width of the field border. Null or 0 draws a hairline (one device
  /// pixel, like WhatsApp). To hide the border, make [borderColor]
  /// transparent.
  final double? borderWidth;

  /// Padding around the text inside the field. SDK default 12 x 6, which
  /// with the 16/20 composer text gives the 32 tall single-line field.
  final EdgeInsetsGeometry? contentPadding;

  /// Composer emoji (smile) affordance color.
  ///
  /// Category-tab **selected** color is driven by
  /// [IsmChatThemeData.primaryColor] in [IsmChatComposerEmojiPicker], not
  /// this field. Defaults to the neutral text color (WhatsApp style).
  final Color? emojiColor;
  final Color? borderColor;

  /// Voice-note recording timer in [IsmChatMessageField].
  final TextStyle? recordingTimerTextStyle;

  /// [EmojiBoard] panel, category bar, and search backgrounds.
  final Color? emojiBoardBackgroundColor;

  /// Unselected category (and search) icons on [EmojiBoard].
  ///
  /// Defaults to [IsmChatDesignTokens.textSecondary]. Selected category
  /// icons use host [IsmChatThemeData.primaryColor] in the picker.
  final Color? emojiBoardCategoryIconColor;

  /// Bottom action bar icons on [EmojiBoard].
  final Color? emojiBoardActionIconColor;
}
