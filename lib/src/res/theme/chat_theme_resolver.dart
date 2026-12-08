import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/src/res/theme/attachment_card_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_design_tokens.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_dialog_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_reaction_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_textfiled_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/contact_info_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/group_info_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/media_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/plain_text_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/profile_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/storage_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/thread_theme.dart';
import 'package:isometrik_chat_flutter/src/utilities/config/chat_config.dart';

/// Resolves SDK screen themes: custom override → [Theme.of] / [Get.isDarkMode].
///
/// Do not wrap screens in [Obx] only for theme — [Get.isDarkMode] is not reactive.
/// Pass [BuildContext] to `*FromConfig(context)` so brightness comes from [Theme].
class IsmChatThemeResolver {
  IsmChatThemeResolver._();

  /// [mode] → [screenThemeMode] → [IsmChatConfig.chatBrightness] → [Theme.of] → [Get.isDarkMode].
  static Brightness brightness(BuildContext context, [Brightness? mode]) {
    if (mode != null) return mode;
    final pageMode = IsmChatConfig.chatTheme.chatPageTheme?.screenThemeMode;
    if (pageMode != null) return pageMode;
    final chatBrightness = IsmChatConfig.chatBrightness;
    if (chatBrightness != null) return chatBrightness;
    return Theme.of(context).brightness;
  }

  /// Same source as [IsmChatConfig.chatTheme] (host [chatBrightness] or Get).
  static bool get isSdkDarkMode => IsmChatConfig.isChatDarkMode;

  /// Whether the host passed `IsmChatPageTheme.mediaTheme`. Screens keep their
  /// pre-token behaviour for host themes and only restyle the SDK default.
  static bool get hasCustomMediaTheme =>
      IsmChatConfig.chatTheme.chatPageTheme?.mediaTheme != null;

  /// Whether the host passed `IsmChatThemeData.profileTheme`.
  static bool get hasCustomProfileTheme =>
      IsmChatConfig.chatTheme.profileTheme != null;

  /// Whether the host passed `IsmChatPageTheme.reactionTheme`.
  static bool get hasCustomReactionTheme =>
      IsmChatConfig.chatTheme.chatPageTheme?.reactionTheme != null;

  /// Whether the host passed a search or composer text-field theme.
  static bool get hasCustomSearchTextFieldTheme =>
      IsmChatConfig.chatTheme.chatPageTheme?.searchTextFiledTheme != null ||
      IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme != null;

  /// In-chat user info (`IsmChatUserInfo`): host `IsmChatThemeData.profileTheme`,
  /// else [IsmChatProfileTheme.fromTokens]. Chat-list profile screens keep
  /// [profileFromConfig].
  static IsmChatProfileTheme inChatProfileFromConfig(BuildContext context) =>
      IsmChatConfig.chatTheme.profileTheme ??
      IsmChatProfileTheme.fromTokens(IsmChatDesignTokens.of(context));

  /// Reactions sheet (`ImsChatShowUserReaction`): host
  /// `IsmChatPageTheme.reactionTheme`, else [IsmChatReactionTheme.fromTokens].
  /// Bubble chips keep [reactionFromConfig].
  static IsmChatReactionTheme reactionSheetFromConfig(BuildContext context) =>
      IsmChatConfig.chatTheme.chatPageTheme?.reactionTheme ??
      IsmChatReactionTheme.fromTokens(IsmChatDesignTokens.of(context));

  static IsmChatAttachmentCardTheme attachmentCard(
    BuildContext context, {
    IsmChatAttachmentCardTheme? custom,
    Brightness? mode,
  }) {
    final defaults = brightness(context, mode) == Brightness.dark
        ? IsmChatAttachmentCardTheme.dark()
        : IsmChatAttachmentCardTheme.light();
    // Hosts that only set background/label still get tile + icon colors.
    return custom?.withDefaults(defaults) ?? defaults;
  }

  static IsmChatAttachmentCardTheme attachmentCardFromConfig(
          BuildContext context) =>
      attachmentCard(
        context,
        custom: IsmChatConfig.chatTheme.chatPageTheme?.attachmentCardTheme,
      );

  static IsmChatMediaTheme media(
    BuildContext context, {
    IsmChatMediaTheme? custom,
    Brightness? mode,
  }) {
    if (custom != null) return custom;
    return brightness(context, mode) == Brightness.dark
        ? IsmChatMediaTheme.dark()
        : IsmChatMediaTheme.light();
  }

  static IsmChatMediaTheme mediaFromConfig(BuildContext context) =>
      media(context, custom: IsmChatConfig.chatTheme.chatPageTheme?.mediaTheme);

  static IsmChatContactInfoTheme contactInfo(
    BuildContext context, {
    IsmChatContactInfoTheme? custom,
    Brightness? mode,
  }) {
    if (custom != null) return custom;
    return brightness(context, mode) == Brightness.dark
        ? IsmChatContactInfoTheme.dark()
        : IsmChatContactInfoTheme.light();
  }

  static IsmChatContactInfoTheme contactInfoFromConfig(BuildContext context) =>
      contactInfo(
        context,
        custom: IsmChatConfig.chatTheme.chatPageTheme?.contactInfoTheme,
      );

  static IsmChatPlainTextTheme plainText(
    BuildContext context, {
    IsmChatPlainTextTheme? custom,
    Brightness? mode,
  }) {
    if (custom != null) return custom;
    return brightness(context, mode) == Brightness.dark
        ? IsmChatPlainTextTheme.dark()
        : IsmChatPlainTextTheme.light();
  }

  static IsmChatPlainTextTheme plainTextFromConfig(BuildContext context) =>
      plainText(
        context,
        custom: IsmChatConfig.chatTheme.chatPageTheme?.plainTextTheme,
      );

  static IsmChatGroupInfoTheme groupInfo(
    BuildContext context, {
    IsmChatGroupInfoTheme? custom,
    Brightness? mode,
  }) {
    if (custom != null) return custom;
    return brightness(context, mode) == Brightness.dark
        ? IsmChatGroupInfoTheme.dark()
        : IsmChatGroupInfoTheme.light();
  }

  static IsmChatGroupInfoTheme groupInfoFromConfig(BuildContext context) =>
      groupInfo(
        context,
        custom: IsmChatConfig.chatTheme.chatPageTheme?.groupInfoTheme,
      );

  static IsmChatProfileTheme profile(
    BuildContext context, {
    IsmChatProfileTheme? custom,
    Brightness? mode,
  }) {
    if (custom != null) return custom;
    return brightness(context, mode) == Brightness.dark
        ? IsmChatProfileTheme.dark()
        : IsmChatProfileTheme.light();
  }

  static IsmChatProfileTheme profileFromConfig(BuildContext context) =>
      profile(context, custom: IsmChatConfig.chatTheme.profileTheme);

  static IsmChatStorageTheme storage(
    BuildContext context, {
    IsmChatStorageTheme? custom,
    Brightness? mode,
  }) {
    if (custom != null) return custom;
    return brightness(context, mode) == Brightness.dark
        ? IsmChatStorageTheme.dark()
        : IsmChatStorageTheme.light();
  }

  /// Manage Storage screen ([IsmChatStorageView]).
  static IsmChatStorageTheme storageFromConfig(BuildContext context) =>
      storage(context, custom: IsmChatConfig.chatTheme.storageTheme);

  static IsmChatThreadTheme thread(
    BuildContext context, {
    IsmChatThreadTheme? custom,
    Brightness? mode,
  }) {
    if (custom != null) return custom;
    return brightness(context, mode) == Brightness.dark
        ? IsmChatThreadTheme.dark()
        : IsmChatThreadTheme.light();
  }

  /// Thread footer + thread panel ([IsmChatThreadView]).
  static IsmChatThreadTheme threadFromConfig(BuildContext context) =>
      thread(context, custom: IsmChatConfig.chatTheme.threadTheme);

  static IsmChatDialogTheme dialog(
    BuildContext context, {
    IsmChatDialogTheme? custom,
    Brightness? mode,
  }) {
    if (custom != null) return custom;
    return brightness(context, mode) == Brightness.dark
        ? IsmChatDialogTheme.dark()
        : IsmChatDialogTheme.light();
  }

  /// Popups / alerts. Uses [Theme.of] brightness when [IsmChatConfig.chatBrightness] is unset.
  static IsmChatDialogTheme dialogFromConfig(BuildContext context) => dialog(
        context,
        custom: IsmChatConfig.chatTheme.dialogTheme,
      );

  static IsmChatTextFiledTheme textField(
    BuildContext context, {
    IsmChatTextFiledTheme? custom,
    Brightness? mode,
  }) {
    final defaults = brightness(context, mode) == Brightness.dark
        ? IsmChatTextFiledTheme.dark()
        : IsmChatTextFiledTheme.light();
    if (custom == null) return defaults;
    return IsmChatTextFiledTheme(
      inputTextStyle: custom.inputTextStyle ?? defaults.inputTextStyle,
      hintTextStyle: custom.hintTextStyle ?? defaults.hintTextStyle,
      decoration: custom.decoration ?? defaults.decoration,
      backgroundColor: custom.backgroundColor ?? defaults.backgroundColor,
      cursorColor: custom.cursorColor ?? defaults.cursorColor,
      textfieldInsets: custom.textfieldInsets ?? defaults.textfieldInsets,
      attchmentColor: custom.attchmentColor ?? defaults.attchmentColor,
      emojiColor: custom.emojiColor ?? defaults.emojiColor,
      borderColor: custom.borderColor ?? defaults.borderColor,
      recordingTimerTextStyle:
          custom.recordingTimerTextStyle ?? defaults.recordingTimerTextStyle,
      emojiBoardBackgroundColor: custom.emojiBoardBackgroundColor ??
          defaults.emojiBoardBackgroundColor ??
          defaults.backgroundColor,
      emojiBoardCategoryIconColor: custom.emojiBoardCategoryIconColor ??
          defaults.emojiBoardCategoryIconColor,
      emojiBoardActionIconColor: custom.emojiBoardActionIconColor ??
          defaults.emojiBoardActionIconColor,
      cameraColor: custom.cameraColor ??
          custom.attchmentColor ??
          defaults.cameraColor,
      borderRadius: custom.borderRadius ?? defaults.borderRadius,
      borderWidth: custom.borderWidth ?? defaults.borderWidth,
      contentPadding: custom.contentPadding ?? defaults.contentPadding,
    );
  }

  /// Message composer ([IsmChatMessageField]).
  static IsmChatTextFiledTheme textFieldFromConfig(BuildContext context) =>
      textField(
        context,
        custom: IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme,
      );

  /// Message search bar ([IsmChatMessageSearchHeader]).
  /// Uses [IsmChatPageTheme.searchTextFiledTheme] when set, else composer theme.
  static IsmChatTextFiledTheme searchTextFieldFromConfig(
          BuildContext context) =>
      textField(
        context,
        custom: IsmChatConfig.chatTheme.chatPageTheme?.searchTextFiledTheme ??
            IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme,
      );

  static IsmChatReactionTheme reaction(
    BuildContext context, {
    IsmChatReactionTheme? custom,
    Brightness? mode,
  }) {
    if (custom != null) return custom;
    return brightness(context, mode) == Brightness.dark
        ? IsmChatReactionTheme.dark()
        : IsmChatReactionTheme.light();
  }

  /// Message reaction chips ([ImsChatReaction]) and user list ([ImsChatShowUserReaction]).
  static IsmChatReactionTheme reactionFromConfig(BuildContext context) =>
      reaction(
        context,
        custom: IsmChatConfig.chatTheme.chatPageTheme?.reactionTheme,
      );
}
