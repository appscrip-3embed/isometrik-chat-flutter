import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatClearConversationBottomSheet extends StatelessWidget {
  const IsmChatClearConversationBottomSheet(this.conversation, {super.key});

  final IsmChatConversationModel conversation;

  @override
  Widget build(BuildContext context) {
    // CupertinoActionSheet resolves its background against the ambient
    // Cupertino brightness, so resolve the label colour the same way to keep
    // neutral actions readable in dark mode.
    final labelStyle = IsmChatStyles.w600Black16.copyWith(
      color: CupertinoDynamicColor.resolve(CupertinoColors.label, context),
    );
    return GetBuilder<IsmChatConversationsController>(
      tag: IsmChat.i.chatListPageTag,
      builder: (controller) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            onPressed: () async {
              IsmChatRoute.goBack();
              await IsmChatConfirmationHelper.present(
                IsmChatConfirmationRequest(
                  type: IsmChatConfirmationType.clearChatMessages,
                  title: IsmChatStrings.clearAllMessages,
                  body: IsmChatStrings.clearChatBody,
                  conversation: conversation,
                  actions: [
                    IsmChatConfirmationAction(
                      id: IsmChatConfirmationActionId.clearChat,
                      isDestructive: true,
                      label: IsmChatStrings.clearChat,
                      onPressed: () => controller.clearAllMessages(
                        conversation.conversationId,
                        fromServer: IsmChatConfirmationHelper
                            .shouldClearMessagesFromServer(conversation),
                      ),
                    ),
                  ],
                ),
              );
            },
            isDestructiveAction: true,
            child: Text(
              IsmChatStrings.clearChat,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          ),
          if (conversation.lastMessageDetails?.customType ==
                  IsmChatCustomMessageType.removeMember &&
              conversation.lastMessageDetails?.userId ==
                  IsmChatConfig.communicationConfig.userConfig.userId) ...[
            CupertinoActionSheetAction(
              onPressed: () async {
                IsmChatRoute.goBack();
                await IsmChatConfirmationHelper.present(
                  IsmChatConfirmationRequest(
                    type: IsmChatConfirmationType.deleteGroup,
                    title: IsmChatStrings.deleteThiGroup,
                    body: IsmChatStrings.deleteGroupBody,
                    conversation: conversation,
                    actions: [
                      IsmChatConfirmationAction(
                        id: IsmChatConfirmationActionId.deleteGroup,
                        isDestructive: true,
                        label: IsmChatStrings.deleteGroup,
                        onPressed: () => controller.deleteChat(
                          conversation.conversationId,
                          deleteFromServer: false,
                        ),
                      ),
                    ],
                  ),
                );
              },
              isDestructiveAction: true,
              child: Text(
                IsmChatStrings.deleteGroup,
                overflow: TextOverflow.ellipsis,
                style: IsmChatStyles.w600Black16
                    .copyWith(color: IsmChatColors.redColor),
              ),
            ),
          ] else ...[
            CupertinoActionSheetAction(
              onPressed: () async {
                IsmChatRoute.goBack();
                if (conversation.isGroup == true) {
                  await controller.showExitGroupDialog(conversation);
                } else {
                  await IsmChatConfirmationHelper.present(
                    IsmChatConfirmationRequest(
                      type: IsmChatConfirmationType.deleteChat,
                      title: IsmChatStrings.deleteChatTitle,
                      body: IsmChatStrings.deleteChatBody,
                      conversation: conversation,
                      actions: [
                        IsmChatConfirmationAction(
                          id: IsmChatConfirmationActionId.deleteChat,
                          isDestructive: true,
                          label: IsmChatStrings.deleteChat,
                          onPressed: () => controller.deleteChat(
                            conversation.conversationId,
                          ),
                        ),
                      ],
                    ),
                  );
                }
              },
              isDestructiveAction: true,
              child: Text(
                conversation.isGroup == true
                    ? IsmChatStrings.exitGroup
                    : IsmChatStrings.deleteChat,
                overflow: TextOverflow.ellipsis,
                style: IsmChatStyles.w600Black16
                    .copyWith(color: IsmChatColors.redColor),
              ),
            ),
          ],
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: IsmChatRoute.goBack,
          child: Text(
            IsmChatStrings.cancel,
            style: labelStyle,
          ),
        ),
      ),
    );
  }
}
