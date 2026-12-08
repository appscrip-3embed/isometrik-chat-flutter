import 'package:azlistview/azlistview.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatForwardView extends StatelessWidget {
  IsmChatForwardView({
    super.key,
    required this.message,
    required this.conversation,
    this.messages,
  });

  /// Message to forward. Ignored when [messages] is given.
  final IsmChatMessageModel message;

  /// Several messages to forward (e.g. from multi-select), sent in order.
  final List<IsmChatMessageModel>? messages;

  List<IsmChatMessageModel> get _messages =>
      messages?.isNotEmpty == true ? messages! : [message];

  final IsmChatConversationModel conversation;

  final converstaionController = IsmChatUtility.conversationController;

  void _onUserTap(
    BuildContext context,
    IsmChatConversationsController controller,
    int index,
  ) {
    final user = controller.forwardedList[index];
    if (!user.isUserSelected &&
        controller.forwardedList.selectedUsers.length > 4) {
      IsmChatContextWidget.showDialogContext(
        content: const AlertDialog(
          title: Text('Alert message...'),
          content: Text('You can only share with up to 5 chats'),
          actions: [
            TextButton(
              onPressed: IsmChatRoute.goBack,
              child: Text(
                'Okay',
                style: TextStyle(fontSize: 15),
              ),
            )
          ],
        ),
      );
    } else {
      controller
        ..onForwardUserTap(index)
        ..isSelectedUser(user.userDetails);
    }
  }

  Future<void> _send(
    BuildContext context,
    IsmChatConversationsController controller,
  ) async {
    if (IsmChatProperties.chatPageProperties.onForwardTap != null) {
      IsmChatProperties.chatPageProperties.onForwardTap!
          .call(context, controller.currentConversation!);
    }

    final userIds = controller.selectedUserList.map((e) => e.userId).toList();
    var anySent = false;
    for (final item in _messages) {
      // messageAllowedConfig is optional. Prefer `?.`
      // + `?? true` (same contract as the
      // MessageAllowedConfig? extension): no filter
      // configured → allow. Never `?? false` — that
      // would block every forward in hosts that do
      // not set a safety filter.
      final allowed = await IsmChatProperties
              .chatPageProperties.messageAllowedConfig
              ?.shouldAllowOutboundSend(
            context: IsmChatConfig.kNavigatorKey.currentContext ??
                IsmChatConfig.context,
            conversation: conversation,
            customType: IsmChatCustomMessageType.forward,
            messageText: item.body,
          ) ??
          true;
      if (!allowed) continue;
      final sent = await controller.sendForwardMessage(
        customType: item.customType?.name ?? '',
        userIds: userIds,
        body: item.body,
        metaData: item.metaData,
        attachments: item.attachments?.map((e) => e.toMap()).toList(),
        isLoading: true,
        closeOnSuccess: false,
      );
      anySent = anySent || sent;
    }
    // Close the picker once, not once per forwarded message. `true` tells
    // the chat page it can leave selection mode.
    if (anySent) IsmChatRoute.goBack<bool>(true);
  }

  @override
  Widget build(BuildContext context) => GetX<IsmChatConversationsController>(
        tag: IsmChat.i.chatListPageTag,
        initState: (_) {
          converstaionController.callApiOrNot = true;
          converstaionController.forwardedList.clear();
          converstaionController.selectedUserList.clear();

          converstaionController.userSearchNameController.clear();
          converstaionController.isLoadResponse = false;
          converstaionController.getNonBlockUserList(
            opponentId: conversation.opponentDetails?.userId,
          );
        },
        builder: (controller) {
          final picker = IsmChatPickerStyle.of(context);
          final selectedCount = controller.selectedUserList.length;
          final emptyState = IsmChatEmptyState(
            icon: Icons.person_search_outlined,
            title: IsmChatStrings.noUserFound,
            titleStyle: picker.emptyStyle,
          );
          return Scaffold(
            backgroundColor: picker.background,
            appBar: IsmChatAppBar(
              title: Text(
                selectedCount == 0
                    ? IsmChatStrings.forwardTo
                    : '${IsmChatStrings.forwardTo} ($selectedCount)',
                style:
                    IsmChatConfig.chatTheme.chatPageHeaderTheme?.titleStyle ??
                        IsmChatStyles.w600White18,
              ),
            ),
            body: Column(
              children: [
                picker.searchBar(
                  controller: controller.userSearchNameController,
                  onChanged: (value) =>
                      _onForwardSearchChanged(controller, value),
                  onClear: () => _onForwardSearchClear(controller),
                ),
                Expanded(
                  child: controller.forwardedList.isEmpty
                      ? controller.isLoadResponse
                          ? emptyState
                          : const IsmChatLoadingDialog()
                      : NotificationListener<ScrollNotification>(
                          onNotification: (scrollNotification) {
                            dismissKeyboardOnPickerScroll(scrollNotification);
                            if (scrollNotification is ScrollEndNotification) {
                              if (scrollNotification.metrics.pixels >
                                  scrollNotification.metrics.maxScrollExtent *
                                      0.7) {
                                controller.getNonBlockUserList(
                                    opponentId: IsmChatConfig
                                        .communicationConfig.userConfig.userId);
                              }
                            }
                            return true;
                          },
                          child: controller.isLoadResponse
                              ? emptyState
                              : AzListView(
                                  data: controller.forwardedList,
                                  itemCount: controller.forwardedList.length,
                                  indexHintBuilder: picker.indexHint,
                                  indexBarMargin: IsmChatDimens.edgeInsets10,
                                  indexBarData: SuspensionUtil.getTagIndexList(
                                      controller.forwardedList),
                                  indexBarHeight:
                                      IsmChatDimens.percentHeight(5),
                                  indexBarWidth: IsmChatDimens.forty,
                                  indexBarItemHeight: IsmChatDimens.twenty,
                                  indexBarOptions: picker.indexBarOptions,
                                  itemBuilder: (_, int index) {
                                    var user = controller.forwardedList[index];
                                    var susTag = user.getSuspensionTag();
                                    if (user.userDetails.userId ==
                                        IsmChatConfig.communicationConfig
                                            .userConfig.userId) {
                                      return const SizedBox.shrink();
                                    }
                                    return Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Offstage(
                                          offstage:
                                              user.isShowSuspension != true ||
                                                  index == 0,
                                          child: IsmChatPickerIndexHeader(
                                            tag: susTag,
                                          ),
                                        ),
                                        IsmChatPickerRow(
                                          avatar: IsmChatImage.profile(
                                            user.userDetails
                                                .userProfileImageUrl,
                                            name: user.userDetails.userName,
                                            dimensions: 44,
                                          ),
                                          title:
                                              Text(user.userDetails.userName),
                                          subtitle:
                                              user.userDetails.userIdentifier,
                                          selected: user.isUserSelected,
                                          onTap: () => _onUserTap(
                                            context,
                                            controller,
                                            index,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                        ),
                ),
                if (controller.selectedUserList.isNotEmpty)
                  IsmChatPickerSelectionBar(
                    chips: [
                      for (final selected in controller.selectedUserList)
                        IsmChatPickerChip(
                          avatar: IsmChatImage.profile(
                            selected.userProfileImageUrl,
                            name: selected.userName,
                            dimensions: 48,
                          ),
                          label: selected.userName,
                          onRemove: () {
                            final index = controller.forwardedList.indexWhere(
                              (e) => e.userDetails.userId == selected.userId,
                            );
                            if (index != -1) {
                              _onUserTap(context, controller, index);
                            }
                          },
                        ),
                    ],
                    action: IsmChatPickerConfirmButton(
                      icon: Icons.send_rounded,
                      onPressed: () => _send(context, controller),
                    ),
                  ),
              ],
            ),
          );
        },
      );

  static void _onForwardSearchChanged(
    IsmChatConversationsController controller,
    String value,
  ) {
    if (value.trim().isEmpty) {
      controller.forwardedList = controller.forwardedListDuplicat
          .map((e) => SelectedMembers(
                isUserSelected: controller.selectedUserList
                    .any((d) => d.userId == e.userDetails.userId),
                userDetails: e.userDetails,
                isBlocked: e.isBlocked,
                tagIndex: e.tagIndex,
              ))
          .toList();
      controller.commonController.handleSorSelectedMembers(
        controller.forwardedList,
      );
      return;
    }
    controller.debounce.run(() {
      controller
        ..isLoadResponse = false
        ..getNonBlockUserList(
          searchTag: value,
          opponentId: IsmChatConfig.communicationConfig.userConfig.userId,
        );
    });
  }

  static void _onForwardSearchClear(IsmChatConversationsController controller) {
    if (controller.forwardedListDuplicat.isNotEmpty) {
      controller.forwardedList = controller.forwardedListDuplicat
          .map(
            (e) => SelectedMembers(
              isUserSelected: controller.selectedUserList
                  .any((d) => d.userId == e.userDetails.userId),
              userDetails: e.userDetails,
              isBlocked: e.isBlocked,
              tagIndex: e.tagIndex,
            ),
          )
          .toList();
      controller.commonController.handleSorSelectedMembers(
        controller.forwardedList,
      );
    }
    if (controller.isLoadResponse) {
      controller.isLoadResponse = false;
    }
  }
}
