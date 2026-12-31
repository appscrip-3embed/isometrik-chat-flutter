import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/src/models/chat_conversation_model.dart';
import 'package:isometrik_chat_flutter/src/models/chat_message_model.dart';
import 'package:isometrik_chat_flutter/src/res/theme/chat_dialog_theme.dart';

/// Identifies which confirmation UI the SDK is showing (block, delete, clear, etc.).
enum IsmChatConfirmationType {
  /// Confirm blocking the opponent.
  confirmBlock,

  /// Confirm unblocking.
  confirmUnblock,

  /// User blocked opponent; composer tap offers unblock.
  blockedByYouPromptUnblock,

  /// Opponent blocked me; info-only.
  cannotBlockOpponent,

  /// Block action while opponent already blocked me.
  cannotBlockWhenTheyBlockedMe,

  /// Delete own message: delete for everyone + delete for me.
  deleteMessageOwn,

  /// Delete opponent message for me only.
  deleteMessageOther,

  /// Multi-select delete (own messages).
  deleteMultipleOwn,

  /// Multi-select delete (other / already deleted for everyone).
  deleteMultipleOther,

  /// Clear all messages in a conversation (chat header / list / info).
  clearChatMessages,

  /// Delete a group conversation.
  deleteGroup,

  /// Delete a 1-1 (or non-group) chat from list or conversation info.
  deleteChat,

  /// Leave / exit a group (Group Info or conversation list).
  exitGroup,

  /// Only-admin warning before exiting a group (assign admin or exit anyway).
  exitGroupOnlyAdmin,

  /// Edit / rename group title (Group Info).
  ///
  /// Host UI should bind a text field to [IsmChatConfirmationRequest.textController]
  /// (pre-filled with the current title). On confirm, call the
  /// [IsmChatConfirmationActionId.changeGroupTitle] action.
  changeGroupTitle,

  /// Make a group public or private (Group Info).
  changeGroupType,

  /// User tapped a reaction they already added to a message.
  alreadyAddedReaction,

  /// Promote a group member to admin (Group Info → member → Make admin).
  makeAdmin,

  /// Dismiss a group member as admin.
  revokeAdmin,

  /// Remove a member from the group.
  removeMember,
}

/// Default look of the SDK dialog for each [IsmChatConfirmationType].
extension IsmChatConfirmationTypeX on IsmChatConfirmationType {
  IsmChatDialogTone get defaultTone => switch (this) {
        IsmChatConfirmationType.confirmBlock ||
        IsmChatConfirmationType.deleteMessageOwn ||
        IsmChatConfirmationType.deleteMessageOther ||
        IsmChatConfirmationType.deleteMultipleOwn ||
        IsmChatConfirmationType.deleteMultipleOther ||
        IsmChatConfirmationType.clearChatMessages ||
        IsmChatConfirmationType.deleteGroup ||
        IsmChatConfirmationType.deleteChat ||
        IsmChatConfirmationType.exitGroup ||
        IsmChatConfirmationType.exitGroupOnlyAdmin ||
        IsmChatConfirmationType.removeMember ||
        IsmChatConfirmationType.revokeAdmin =>
          IsmChatDialogTone.destructive,
        IsmChatConfirmationType.blockedByYouPromptUnblock ||
        IsmChatConfirmationType.cannotBlockOpponent ||
        IsmChatConfirmationType.cannotBlockWhenTheyBlockedMe =>
          IsmChatDialogTone.warning,
        IsmChatConfirmationType.confirmUnblock ||
        IsmChatConfirmationType.alreadyAddedReaction ||
        IsmChatConfirmationType.makeAdmin =>
          IsmChatDialogTone.info,
        IsmChatConfirmationType.changeGroupType ||
        IsmChatConfirmationType.changeGroupTitle =>
          IsmChatDialogTone.neutral,
      };

  IconData? get defaultIcon => switch (this) {
        IsmChatConfirmationType.confirmBlock => Icons.block_rounded,
        IsmChatConfirmationType.confirmUnblock ||
        IsmChatConfirmationType.blockedByYouPromptUnblock =>
          Icons.lock_open_rounded,
        IsmChatConfirmationType.cannotBlockOpponent ||
        IsmChatConfirmationType.cannotBlockWhenTheyBlockedMe =>
          Icons.do_not_disturb_on_outlined,
        IsmChatConfirmationType.deleteMessageOwn ||
        IsmChatConfirmationType.deleteMessageOther ||
        IsmChatConfirmationType.deleteMultipleOwn ||
        IsmChatConfirmationType.deleteMultipleOther ||
        IsmChatConfirmationType.deleteGroup ||
        IsmChatConfirmationType.deleteChat =>
          Icons.delete_outline_rounded,
        IsmChatConfirmationType.clearChatMessages =>
          Icons.cleaning_services_outlined,
        IsmChatConfirmationType.exitGroup => Icons.logout_rounded,
        IsmChatConfirmationType.exitGroupOnlyAdmin ||
        IsmChatConfirmationType.makeAdmin =>
          Icons.admin_panel_settings_outlined,
        IsmChatConfirmationType.revokeAdmin => Icons.remove_moderator_outlined,
        IsmChatConfirmationType.removeMember => Icons.person_remove_outlined,
        IsmChatConfirmationType.changeGroupType ||
        IsmChatConfirmationType.changeGroupTitle =>
          null,
        IsmChatConfirmationType.alreadyAddedReaction =>
          Icons.emoji_emotions_outlined,
      };
}

/// Action ids map to the same SDK handlers as default alert dialog buttons.
enum IsmChatConfirmationActionId {
  block,
  unblock,
  deleteForEveryone,
  deleteForMe,
  clearChat,
  deleteGroup,
  deleteChat,
  exitGroup,
  leaveGroupAndDeleteForMe,
  changeGroupTitle,
  changeGroupType,
  dismiss,
  cannotBlockWhenTheyBlockedMe,
  makeAdmin,
  revokeAdmin,
  removeMember,
}

/// One confirm/cancel control; [onPressed] runs the same logic as the default dialog.
class IsmChatConfirmationAction {
  const IsmChatConfirmationAction({
    required this.id,
    required this.label,
    required this.onPressed,
    this.isDestructive = false,
  });

  final IsmChatConfirmationActionId id;
  final String label;
  final VoidCallback onPressed;

  /// Hint for host custom UI: this action deletes / removes / blocks.
  final bool isDestructive;
}

/// Payload passed to [ChatConfirmationPresenter] for confirmations.
class IsmChatConfirmationRequest {
  const IsmChatConfirmationRequest({
    required this.type,
    required this.title,
    required this.actions,
    this.body,
    this.content,
    this.textController,
    this.cancelLabel,
    this.onCancel,
    this.conversation,
    this.message,
    this.messages,
    this.messageCount,
    this.tone,
    this.icon,
  });

  final IsmChatConfirmationType type;
  final String title;

  /// Optional message under [title] (e.g. exit-group explanation).
  /// Host custom UI can show this; SDK default renders it as dialog content
  /// when [content] is null.
  final String? body;

  /// Optional custom dialog body (e.g. text field for [changeGroupTitle]).
  /// Takes precedence over [body] in the SDK default dialog.
  final Widget? content;

  /// Pre-filled input for dialogs that need text (e.g. change group title).
  /// Host custom UI should bind a [TextField] to this controller; the confirm
  /// [IsmChatConfirmationAction.onPressed] reads the final value from it.
  final TextEditingController? textController;

  final List<IsmChatConfirmationAction> actions;
  final String? cancelLabel;
  final VoidCallback? onCancel;
  final IsmChatConversationModel? conversation;
  final IsmChatMessageModel? message;
  final List<IsmChatMessageModel>? messages;
  final int? messageCount;

  /// Dialog tone. Null → [IsmChatConfirmationTypeX.defaultTone] of [type].
  final IsmChatDialogTone? tone;

  /// Badge icon. Null → [IsmChatConfirmationTypeX.defaultIcon] of [type].
  final IconData? icon;

  IsmChatDialogTone get resolvedTone => tone ?? type.defaultTone;

  IconData? get resolvedIcon => icon ?? type.defaultIcon;

  IsmChatConfirmationAction? actionById(IsmChatConfirmationActionId id) {
    for (final action in actions) {
      if (action.id == id) return action;
    }
    return null;
  }
}
