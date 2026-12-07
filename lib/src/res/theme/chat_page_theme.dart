import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/src/res/theme/attachment_card_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_center_messgae_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_message_constraints.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_message_focused_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_message_hover_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_message_status_them.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_message_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_reaction_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_replay_messae_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_send_button_them.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_textfiled_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/contact_info_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/group_info_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/media_theme.dart';
import 'package:isometrik_chat_flutter/src/res/theme/plain_text_theme.dart';

/// Chat page styling and optional per-screen theme overrides.
///
/// **SDK defaults (recommended):** omit [mediaTheme], [contactInfoTheme],
/// [groupInfoTheme], and [attachmentCardTheme]. Set [IsmChatConfig.chatLightTheme] /
/// [chatDarkTheme] (or toggle [Get.isDarkMode]) and the SDK picks light/dark UI.
///
/// **Mode only:** set [screenThemeMode] to [Brightness.light] or [Brightness.dark]
/// without passing full screen theme objects.
///
/// **Full customize:** pass e.g. [IsmChatMediaTheme] with your colors.
class IsmChatPageTheme {
  IsmChatPageTheme({
    this.profileImageSize,
    this.messageSelectionColor,
    this.selfMessageTheme,
    this.opponentMessageTheme,
    this.messageBubblePadding,
    this.contactMessagePadding,
    this.pageDecoration,
    this.backgroundColor,
    this.sendButtonTheme,
    this.textFiledTheme,
    this.centerMessageTheme,
    this.replyMessageTheme,
    this.messageStatusTheme,
    this.messageHoverTheme,
    this.reactionTheme,
    this.messageConstraints,
    this.searchTextFiledTheme,
    this.messgaeFocusedTheme,
    this.attachmentCardTheme,
    this.contactInfoTheme,
    this.mediaTheme,
    this.groupInfoTheme,
    this.plainTextTheme,
    this.screenThemeMode,
    this.searchHighlightColor,
    this.searchActiveHighlightColor,
    this.messageFlashColor,
  });

  /// When set and per-screen themes are null, SDK defaults use this brightness.
  /// When null, [Get.isDarkMode] is used.
  final Brightness? screenThemeMode;

  final double? profileImageSize;
  final Color? messageSelectionColor;

  /// In-chat message search: background behind matched text in bubbles.
  /// Null → SDK amber tint for light/dark.
  final Color? searchHighlightColor;

  /// In-chat message search: background behind matched text in the focused
  /// match (the one the ▲ / ▼ bar points at). Null → stronger SDK amber.
  final Color? searchActiveHighlightColor;

  /// Brief tint painted over a bubble after jumping to it (e.g. tapping a
  /// reply quote scrolls to the original message and flashes it).
  /// Painted over the bubble fill, under the content. Null → a neutral
  /// shade that darkens light bubbles and lightens dark ones.
  final Color? messageFlashColor;
  final IsmChatMessageTheme? selfMessageTheme;
  final IsmChatMessageTheme? opponentMessageTheme;

  /// Single knob for inner bubble content padding.
  ///
  /// Applies to **every** bubble message type because they all render inside
  /// `MessageBubble` → `IsmChatMessageWrapper` (text, audio, image, video,
  /// location, contact, file, reply, forward, link, deleted, social, call, …).
  /// Center/system messages (date, join/leave, admin, …) are unchanged.
  ///
  /// Null keeps the SDK default
  /// (`EdgeInsets.only(left: 5, top: 5, right: 5, bottom: 20)` when
  /// time/status is shown inside the bubble). Plain text bubbles also get 5
  /// extra top and bottom; setting this value replaces that extra too.
  ///
  /// Example for design 10×13 with inner time/status:
  /// `EdgeInsets.fromLTRB(10, 13, 10, 20)`.
  ///
  /// Prefer [resolveBubblePadding] when reading this value in SDK code.
  final EdgeInsets? messageBubblePadding;

  /// Padding of the contact message content, not the bubble chrome. Bubble
  /// inset still comes from [messageBubblePadding].
  ///
  /// - In the chat bubble: pads the avatar / name / time section above the
  ///   divider. Null → `EdgeInsets.fromLTRB(6, 5, 6, 0)`.
  /// - Standalone card (e.g. thread panel): pads the card. Null →
  ///   `EdgeInsets.all(10)`.
  final EdgeInsets? contactMessagePadding;

  final Decoration? pageDecoration;
  final Color? backgroundColor;

  final IsmChatSendButtonTheme? sendButtonTheme;

  /// Composer ([IsmChatMessageField]). Null → SDK light/dark via [IsmChatThemeResolver.textFieldFromConfig].
  final IsmChatTextFiledTheme? textFiledTheme;
  final IsmChatTextFiledTheme? searchTextFiledTheme;
  final IsmChatCenterMessageTheme? centerMessageTheme;
  final IsmChatReplyMessageTheme? replyMessageTheme;
  final IsmChatMessageStatusTheme? messageStatusTheme;
  final IsmChatMessageHoverTheme? messageHoverTheme;

  /// Message reaction chips ([ImsChatReaction]) and user list ([ImsChatShowUserReaction]).
  final IsmChatReactionTheme? reactionTheme;

  final IsmChatMessageConstraints? messageConstraints;
  final IsmChatFocusedMessageTheme? messgaeFocusedTheme;

  /// Attachment sheet ([IsmChatAttachmentCard]). Null → SDK light/dark default.
  final IsmChatAttachmentCardTheme? attachmentCardTheme;

  /// Shared contacts ([IsmChatContactsInfoView]). Null → SDK light/dark default.
  final IsmChatContactInfoTheme? contactInfoTheme;

  /// Conversation media ([IsmMedia]). Null → SDK light/dark default.
  final IsmChatMediaTheme? mediaTheme;

  /// Group / conversation info ([IsmChatConverstaionInfoView]). Null → SDK default.
  final IsmChatGroupInfoTheme? groupInfoTheme;

  /// Plain Text (code block) bubble tile and viewer. Null → SDK light/dark default.
  final IsmChatPlainTextTheme? plainTextTheme;

  /// Resolves bubble content padding for all bubble message types.
  ///
  /// Pass [custom] from [messageBubblePadding] (or null for SDK defaults).
  /// Media grids keep a minimum bottom inset so time/status stay visible.
  ///
  /// [timeStatusInContent] is `true` when the message body itself makes room
  /// for (or paints) the time row — plain text keeps it on the last line,
  /// contact paints it above its divider — so no bottom time strip is needed.
  static EdgeInsets resolveBubblePadding({
    EdgeInsets? custom,
    bool isMediaGrid = false,
    bool gridHasCaption = false,
    bool showTimeStatusInner = true,
    bool timeStatusInContent = false,
  }) {
    if (!showTimeStatusInner || timeStatusInContent) {
      return custom ?? const EdgeInsets.all(5);
    }
    if (isMediaGrid) {
      final minBottom = gridHasCaption ? 25.0 : 20.0;
      return EdgeInsets.only(
        top: custom?.top ?? 5,
        left: custom?.left ?? 5,
        right: custom?.right ?? 5,
        bottom: custom != null && custom.bottom > minBottom
            ? custom.bottom
            : minBottom,
      );
    }
    return custom ??
        const EdgeInsets.only(left: 5, top: 5, right: 5, bottom: 20);
  }
}
