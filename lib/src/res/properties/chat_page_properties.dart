import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatPageProperties {
  IsmChatPageProperties({
    this.header,
    this.placeholder,
    this.messageBuilder,
    this.textMessageWithLinkBuilder,
    this.attachments = IsmChatAttachmentType.values,
    List<IsmChatFeature>? features,
    this.isAllowedDeleteChatFromLocal = false,
    this.attachmentConfig,
    this.messageAllowedConfig,
    this.forwardToUserList,
    this.onForwardTap,
    this.onAddGroupMembersTap,
    this.emojiIcon,
    this.composerIcons = const IsmChatComposerIcons(),
    this.meessageFieldFocusNode,
    this.chatInputAreaBuilder,
    @Deprecated('Use chatInputAreaBuilder instead')
    this.messageFieldBuilder,
    this.messageFieldSuffix,
    this.onCallBlockUnblock,
    this.onBlockUnblockSuccess,
    this.chatConfirmationPresenter,
    this.onCoverstaionStatus,
    this.messageSenderProfileBuilder,
    this.messageSenderNameBuilder,
    this.messageSenderName,
    this.conversationCreatedMessageBuilder,
    this.messageSenderProfileUrl,
    this.messageInfoAcknowldge,
    this.isSendMediaAllowed,
    this.mentionUserName,
    this.mentionUserProfileUrl,
    this.onMessageTap,
    this.isShowMessageBlur,
    this.loggedInUser,
    this.messageStatus,
    this.textFieldActions,
    this.inputFormatters,
    this.enableInteractiveSelection = true,
    this.contextMenuBuilder,
    this.messageInputHintText,
    this.shouldShowHoverHold,
    this.backgroundImageUrl,
    this.canReplayMessage,
    this.conversationDetailsApiInterval = const Duration(minutes: 1),
    this.enablePaidMediaHandling = false,
    this.contactMessageAvatarBuilder,
    this.voiceMessagePlayIcon,
    this.voiceMessagePauseIcon,
    this.voiceMessageLoadingIcon,
    this.voiceMessageWaveColorMe,
    this.voiceMessageWaveColorOpponent,
    this.voiceMessageProgressOverlayColorMe,
    this.voiceMessageProgressOverlayColorOpponent,
    this.onUserConversationInfoTap,
    this.giphyApiKey,
    this.userProfileActionsBuilder,
    this.groupInfoActionsBuilder,
    this.groupInfoSectionBuilder,
  }) : features = features ?? ismChatDefaultPageFeatures;

  final Widget? placeholder;

  final bool isAllowedDeleteChatFromLocal;

  /// Emoji button icon in the message composer.
  ///
  /// Prefer [IsmChatComposerIcons.emoji] on [composerIcons]; this is the
  /// fallback when that is null.
  final Widget? emojiIcon;

  /// Composer icons (attachment, camera, emoji, keyboard, mic, send) for the
  /// chat and thread composers. Null fields keep the SDK icons.
  final IsmChatComposerIcons composerIcons;

  /// Host-owned area below the message list (strip + composer).
  ///
  /// Use this for Share carousel, Common Questions, custom composer, or any
  /// combination. SDK adds **no** divider/padding — include chrome in your
  /// widget. Pass [defaultComposer] through to keep the SDK input bar.
  ///
  /// When set, this **wins** over [messageFieldBuilder]. Omit both → SDK
  /// default composer only (production UI unchanged).
  ///
  /// Example:
  /// ```dart
  /// chatInputAreaBuilder: (context, conversation, defaultComposer) {
  ///   return Column(
  ///     mainAxisSize: MainAxisSize.min,
  ///     children: [
  ///       YourStrip(conversation: conversation),
  ///       defaultComposer, // or YourComposer()
  ///     ],
  ///   );
  /// },
  /// ```
  final ChatInputAreaBuilder? chatInputAreaBuilder;

  /// Replaces the **entire chat composer** (typing / message input area).
  ///
  /// **Deprecated:** use [chatInputAreaBuilder] instead (pass your bar, or
  /// `defaultComposer`, in that builder). Still honored when
  /// [chatInputAreaBuilder] is omitted.
  ///
  /// Return a widget to render your own bottom bar. Return `null` (or omit)
  /// to keep the SDK default [IsmChatMessageField] — production UI unchanged.
  ///
  /// Restriction states still apply first (left/removed from group, deleted
  /// opponent, [messageAllowedConfig]). Drive actions via `IsmChat.i`
  /// (`sendComposerText`, `openComposerAttachments`, `onComposerTextChanged`,
  /// `chatInputController`, etc.).
  @Deprecated('Use chatInputAreaBuilder instead')
  final WidgetCallback? messageFieldBuilder;

  /// Extra widget inside the mobile composer field, just left of the emoji
  /// button. Hidden while editing a message. Wrap it in your own tap handler.
  final ConversationWidgetBuilder? messageFieldSuffix;

  final MessageWidgetBuilder? messageBuilder;

  /// Replaces the **full message bubble** when `customType` is text and
  /// [IsmChatMessageModel.hasValidWebLink] is true.
  ///
  /// Your widget is shown as-is (no SDK bubble background, padding, or RichText).
  /// Include time/status in your UI if needed. Return `null` for the default bubble.
  ///
  /// Example:
  /// ```dart
  /// textMessageWithLinkBuilder: (context, message) => MyLinkPreviewCard(
  ///   url: message.firstValidWebLink!,
  ///   body: message.body,
  ///   sentByMe: message.sentByMe,
  /// ),
  /// ```
  final TextMessageWithLinkBuilder? textMessageWithLinkBuilder;

  final MessageSenderInfoBuilder? messageSenderProfileBuilder;

  final MessageSenderInfoBuilder? messageSenderNameBuilder;

  final MessageSenderInfoCallback? messageSenderName;

  /// Custom host-app UI for `conversationCreated` center/system messages.
  ///
  /// Return `null` to use the SDK default widget.
  final ConversationCreatedMessageBuilder? conversationCreatedMessageBuilder;

  final MessageSenderInfoCallback? messageSenderProfileUrl;

  final UserDetailsStringCallback? mentionUserName;

  final UserDetailsStringCallback? mentionUserProfileUrl;

  /// It is an optional parameter which take List of `IsmChatAttachmentType` which is an enum.
  /// Pass in the types of attachments that you want to allow.
  ///
  /// Defaults to all
  final List<IsmChatAttachmentType> attachments;

  /// It is an optional parameter which take List of `IsmChatFeature` which is an enum.
  /// Pass in the types of features that you want to allow.
  ///
  /// Defaults to all
  final List<IsmChatFeature> features;

  final IsmChatPageHeaderProperties? header;

  /// Pre-send allow / block / keep-local gate (phishing safety, host policy).
  ///
  /// Prefer [MessageAllowedConfig.onBeforeSendMessage] +
  /// [MessageAllowedConfig.onMessageSendBlocked] for Hookup-style local
  /// filters — see docs on [MessageAllowedConfig].
  final MessageAllowedConfig? messageAllowedConfig;

  /// It is an optional parameter you can use for attachments configuration
  /// you can use for size and how to show per Lines
  final AttachmentConfig? attachmentConfig;

  /// It is an optional parameter you can use for forward to user list
  /// you can use for show user list in forward screen
  final ForwardMessageInfoBuilder? forwardToUserList;

  /// Required parameter
  ///
  /// Primarily designed for nagivating to Message screen
  ///
  /// ```dart
  /// ConversationVoidCallback? onForwardTap;
  /// ```
  ///
  /// `IsmChatConversationModel` gives data of current chat, it could be used for local storage or state variables
  final ConversationVoidCallback? onForwardTap;

  /// Optional callback when admin taps add-members in group info.
  ///
  /// If provided, host app handles navigation.
  /// If null, SDK opens default `IsmChatGroupEligibleUser` screen.
  final ConversationVoidCallback? onAddGroupMembersTap;

  /// It is an optional parameter for Message send text fieled
  /// You can check keyboard open or not with this parameter
  final MeessageFieldFocusNode? meessageFieldFocusNode;

  /// Optional parameter
  ///
  /// Primarily designed for block, UnBlock to User
  ///
  /// ```dart
  /// Future<ConversationVoidCallback>? onCallBlockUnblock
  /// ```
  ///
  /// Deprecated: The SDK now performs block/unblock internally.
  ///
  /// Use [onBlockUnblockSuccess] for app-side customizations after success.
  @Deprecated('SDK now blocks/unblocks internally; use onBlockUnblockSuccess')
  final FutureConversationVoidCallback? onCallBlockUnblock;

  /// Called **after** the SDK successfully blocks/unblocks a user.
  ///
  /// Use this for app-side customizations (toast/snackbar, analytics, navigation,
  /// refreshing your own state).
  ///
  /// - `didBlock`: true when block succeeded, false when unblock succeeded.
  final BlockUnblockSuccessCallback? onBlockUnblockSuccess;

  /// Custom UI for confirmations before destructive actions (block, delete message,
  /// clear chat, delete chat/group, exit group from list or Group Info),
  /// change group title, and duplicate reaction alerts
  /// ([IsmChatConfirmationType.alreadyAddedReaction]).
  ///
  /// Return `true` when your UI handled the request. Return `false` for types
  /// that should use the SDK default [IsmChatAlertDialogBox]. Branch on
  /// [IsmChatConfirmationType] and [IsmChatConfirmationActionId] as needed.
  ///
  /// Exit group types:
  /// - [IsmChatConfirmationType.exitGroup] — Leave Group / Leave and Delete for Me
  ///   ([IsmChatConfirmationActionId.exitGroup],
  ///   [IsmChatConfirmationActionId.leaveGroupAndDeleteForMe]); Cancel uses dialog dismiss
  /// - [IsmChatConfirmationType.exitGroupOnlyAdmin] — only-admin warning first
  ///
  /// Change group title ([IsmChatConfirmationType.changeGroupTitle]):
  /// bind a text field to [IsmChatConfirmationRequest.textController], then on
  /// confirm call [IsmChatConfirmationActionId.changeGroupTitle].
  ///
  /// On confirm, pop your route then call [IsmChatConfirmationAction.onPressed].
  final ChatConfirmationPresenter? chatConfirmationPresenter;

  /// Required parameter
  ///
  /// Primarily designed for nagivating to Message screen
  ///
  /// ```dart
  /// ConversationVoidCallback? onCoverstaionStatus;
  /// ```
  ///
  /// `IsmChatConversationModel` gives data of current chat, it could be used for local storage or state variables
  final ConversationVoidCallback? onCoverstaionStatus;

  /// Optional parameter
  ///
  /// Primarily designed for check messgae info
  ///
  final IsmChatPageMessageAcknowldgeProperties? messageInfoAcknowldge;

  final Future<bool?>? Function(BuildContext, IsmChatConversationModel?)?
      isSendMediaAllowed;

  final MessageFutureCallback? onMessageTap;

  final MessageRecordsCallback? isShowMessageBlur;

  final Widget? loggedInUser;

  final IsmChatMessgaeStatusProperties? messageStatus;

  final Widget? textFieldActions;

  /// Input formatters for the message composer field.
  ///
  /// Example:
  /// ```dart
  /// inputFormatters: [
  ///   FilteringTextInputFormatter.deny(RegExp(r'\\n')),
  /// ],
  /// ```
  final List<TextInputFormatter>? inputFormatters;

  /// Whether selection handles/copy-paste interaction is enabled
  /// in the message composer field.
  final bool enableInteractiveSelection;

  /// Custom context menu builder for the message composer field.
  ///
  /// Useful for custom copy/paste menus on iOS/Android/Desktop.
  final EditableTextContextMenuBuilder? contextMenuBuilder;

  /// Placeholder for the message input field.
  ///
  /// Null (default) shows no placeholder, like WhatsApp. Pass e.g.
  /// `IsmChatStrings.hintText` for the SDK's localized "Type a message".
  final String? messageInputHintText;

  final bool? Function(
          BuildContext, IsmChatConversationModel?, IsmChatMessageModel)?
      shouldShowHoverHold;

  final String? backgroundImageUrl;

  final MessageCallback? canReplayMessage;

  /// Configurable interval for periodic conversation details API calls.
  ///
  /// This duration determines how frequently the conversation details
  /// are fetched from the API to keep the conversation data up-to-date.
  ///
  /// Defaults to 1 minute (`Duration(minutes: 1)`).
  ///
  /// Example:
  /// ```dart
  /// IsmChatPageProperties(
  ///   conversationDetailsApiInterval: Duration(seconds: 30), // Every 30 seconds
  /// )
  /// ```
  final Duration conversationDetailsApiInterval;

  /// Enable paid media handling for external processing.
  ///
  /// When enabled, selected media (images/videos) will be delegated to external handler
  /// via [IsmChat.i.onPaidMediaSend] when user clicks send button, instead of being
  /// sent through the normal SDK flow.
  ///
  /// Defaults to `false`.
  ///
  /// Example:
  /// ```dart
  /// IsmChatPageProperties(
  ///   enablePaidMediaHandling: true,
  /// )
  /// ```
  ///
  /// **Note:** When enabled, you must set the delegate callback:
  /// - [IsmChat.i.onPaidMediaSend] - Called when user clicks send with selected media.
  ///   The delegate should show paid/free screen and send message from outside SDK.
  final bool enablePaidMediaHandling;

  /// Customize the avatar/profile UI shown inside a **contact message bubble**.
  ///
  /// This is used by `IsmChatContactMessage` (custom type: contact) to render
  /// each contact's picture. Return `null` to fall back to the SDK default
  /// avatar (`IsmChatImage.profile` / placeholder asset).
  ///
  /// Note: This does not affect the main message sender profile; for that use
  /// [messageSenderProfileBuilder].
  final ContactMessageAvatarBuilder? contactMessageAvatarBuilder;

  /// Icon widget for **play** in voice message button.
  ///
  /// If null, SDK uses the default `Icons.play_arrow`.
  final Widget? voiceMessagePlayIcon;

  /// Icon widget for **pause** in voice message button.
  ///
  /// If null, SDK uses the default `Icons.pause`.
  final Widget? voiceMessagePauseIcon;

  /// Icon/widget shown while voice message is loading/configuring.
  ///
  /// If null, SDK uses a small `CircularProgressIndicator`.
  final Widget? voiceMessageLoadingIcon;

  /// Waveform/bar color for voice messages sent by me.
  ///
  /// Used by the cached noise widget created in `IsmChatPageController.getNoise`.
  /// If null, SDK defaults to white.
  final Color? voiceMessageWaveColorMe;

  /// Waveform/bar color for voice messages sent by opponent.
  ///
  /// If null, SDK defaults to grey.
  final Color? voiceMessageWaveColorOpponent;

  /// Moving progress overlay color for voice messages sent by me.
  ///
  /// If null, SDK derives it from `meBgColor` with opacity.
  final Color? voiceMessageProgressOverlayColorMe;

  /// Moving progress overlay color for voice messages sent by opponent.
  ///
  /// If null, SDK derives it from `opponentBgColor` with opacity.
  final Color? voiceMessageProgressOverlayColorOpponent;

  /// Called when user taps the **1-1 chat** (non-group) profile image or name
  /// inside `IsmChatConverstaionInfoView`.
  ///
  /// Use this when you want to open your app-side user profile screen.
  /// If null, SDK keeps its existing behavior (e.g. opens profile image preview).
  final ConversationVoidCallback? onUserConversationInfoTap;

  /// Giphy API key for the in-chat GIF and sticker picker.
  ///
  /// Get a free key at https://developers.giphy.com/
  /// Requires [IsmChatFeature.giphyPicker] in [features].
  final String? giphyApiKey;

  /// Extra quick actions (e.g. Voice / Video call) after **Message** on a
  /// user's profile — the same idea as [IsmChatPageHeaderProperties.actionBuilder]
  /// for the chat header.
  ///
  /// Rendered in:
  /// - the user profile sheet opened by tapping an @mention, or a group
  ///   sender's avatar / name next to a message;
  /// - Contact Info ([IsmChatUserInfo]) for other users.
  ///
  /// Return an empty list (or omit) for no extra actions.
  ///
  /// Example:
  /// ```dart
  /// userProfileActionsBuilder: (context, user, conversation) => [
  ///   IsmChatProfileAction(
  ///     icon: const Icon(Icons.call_outlined),
  ///     label: 'Voice',
  ///     onTap: () => myCalls.startAudio(user.userId),
  ///   ),
  ///   IsmChatProfileAction(
  ///     icon: const Icon(Icons.videocam_outlined),
  ///     label: 'Video',
  ///     onTap: () => myCalls.startVideo(user.userId),
  ///   ),
  /// ],
  /// ```
  final UserProfileActionsBuilder? userProfileActionsBuilder;

  /// Extra quick actions (e.g. group Voice / Video call) after **Search** in
  /// the group info header ([IsmChatConverstaionInfoView] for groups).
  ///
  /// 1:1 conversation info uses [userProfileActionsBuilder] instead.
  /// Return an empty list (or omit) for no extra actions.
  final GroupInfoActionsBuilder? groupInfoActionsBuilder;

  /// Extra section on group info ([IsmChatConverstaionInfoView] for groups),
  /// between the participants and Clear chat / Exit group.
  ///
  /// Rebuilt when the conversation changes. An [IsmChatSectionCard] matches
  /// the sections around it. Return `null` (or omit) for no section.
  final GroupInfoSectionBuilder? groupInfoSectionBuilder;
}
