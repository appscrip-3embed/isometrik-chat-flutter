import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Banner shown in place of the composer when the user cannot send, e.g.
/// after leaving or being removed from a group.
///
/// Shared by the chat page and the thread panel so both look the same.
/// Internal to the SDK (not exported).
class IsmChatMessageNotAllowedBanner extends StatelessWidget {
  const IsmChatMessageNotAllowedBanner({
    required this.showMessage,
    this.messageWidget,
    super.key,
  });

  /// The message text to display when message input is not allowed.
  final String showMessage;

  /// Optional custom widget to display instead of the default text message.
  final Widget? messageWidget;

  /// True when [conversation] is a group the signed-in user has left or was
  /// removed from, so the composer must be replaced by this banner.
  ///
  /// [isActionAllowed] is the chat page flag of the same name (true = the
  /// conversation-details API reported the user as no longer a member).
  static bool isOutOfGroup(
    IsmChatConversationModel? conversation, {
    bool isActionAllowed = false,
  }) =>
      conversation?.isGroup == true &&
      (isActionAllowed || conversation!.isCurrentUserOutOfGroup);

  /// Banner copy for a group the signed-in user is no longer part of:
  /// "removed" when an admin removed them, otherwise "left".
  static String outOfGroupMessage(IsmChatConversationModel? conversation) =>
      conversation?.isCurrentUserRemovedFromGroup == true
          ? IsmChatStrings.removeGroupMessage
          : IsmChatStrings.leftGroupMessage;

  @override
  Widget build(BuildContext context) => Container(
        color: IsmChatConfig.chatTheme.backgroundColor,
        width: double.maxFinite,
        child: SafeArea(
          child: Center(
            child: SizedBox(
              width: IsmChatDimens.percentWidth(.9),
              child: messageWidget ??
                  Text(
                    showMessage,
                    style: IsmChatResponsive.isWeb(context)
                        ? IsmChatStyles.w600Black20
                        : IsmChatStyles.w600Black12,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                  ),
            ),
          ),
        ),
      );
}
