import 'package:azlistview/azlistview.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Add participants to a group. Styled by [IsmChatPickerStyle].
class IsmChatGroupEligibleUser extends StatelessWidget {
  const IsmChatGroupEligibleUser({super.key});

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        initState: (_) {
          var chatPageController = IsmChatUtility.chatPageController;
          chatPageController
            ..groupEligibleUser.clear()
            ..canCallCurrentApi = false
            ..participnatsEditingController.clear()
            ..getEligibleMembers(
                conversationId:
                    chatPageController.conversation?.conversationId ?? '',
                limit: 20);
        },
        builder: (controller) {
          final picker = IsmChatPickerStyle.of(context);
          final selectedCount =
              controller.groupEligibleUser.selectedUsers.length;
          return Scaffold(
            backgroundColor: picker.background,
            resizeToAvoidBottomInset: false,
            appBar: IsmChatAppBar(
              onBack: !IsmChatResponsive.isWeb(context)
                  ? null
                  : () => IsmChatUtility
                          .conversationController.isRenderChatPageaScreen =
                      IsRenderChatPageScreen.coversationInfoView,
              title: Text(
                selectedCount == 0
                    ? IsmChatStrings.addParticioants
                    : '${IsmChatStrings.addParticioants} ($selectedCount)',
                style:
                    IsmChatConfig.chatTheme.chatPageHeaderTheme?.titleStyle ??
                        IsmChatStyles.w600White18,
              ),
            ),
            body: Column(
              children: [
                picker.searchBar(
                  controller: controller.participnatsEditingController,
                  hintText: IsmChatStrings.searchUser,
                  onChanged: controller.addParticipantSearch,
                  onClear: () => controller.addParticipantSearch(''),
                ),
                Expanded(
                  child: controller.groupEligibleUser.isEmpty
                      ? controller.participnatsEditingController.text
                              .trim()
                              .isNotEmpty
                          ? IsmChatEmptyState(
                              icon: Icons.person_search_outlined,
                              title: IsmChatStrings.noUserFound,
                              titleStyle: picker.emptyStyle,
                            )
                          : const IsmChatLoadingDialog()
                      : NotificationListener<ScrollNotification>(
                          onNotification: (scrollNotification) {
                            dismissKeyboardOnPickerScroll(scrollNotification);
                            if (scrollNotification is ScrollEndNotification) {
                              if (scrollNotification.metrics.pixels >
                                  scrollNotification.metrics.maxScrollExtent *
                                      0.7) {
                                controller.getEligibleMembers(
                                  conversationId:
                                      controller.conversation?.conversationId ??
                                          '',
                                  limit: 20,
                                );
                              }
                            }
                            return true;
                          },
                          child: AzListView(
                            data: controller.groupEligibleUser,
                            itemCount: controller.groupEligibleUser.length,
                            physics: const BouncingScrollPhysics(),
                            indexHintBuilder: picker.indexHint,
                            indexBarData: SuspensionUtil.getTagIndexList(
                                controller.groupEligibleUser),
                            indexBarMargin: IsmChatDimens.edgeInsets10,
                            indexBarHeight: IsmChatDimens.percentHeight(5),
                            indexBarWidth: IsmChatDimens.forty,
                            indexBarItemHeight: IsmChatDimens.twenty,
                            indexBarOptions: picker.indexBarOptions,
                            itemBuilder: (_, int index) {
                              var user = controller.groupEligibleUser[index];
                              var susTag = user.getSuspensionTag();
                              if (user.userDetails.userId ==
                                  IsmChatConfig
                                      .communicationConfig.userConfig.userId) {
                                return const SizedBox.shrink();
                              }
                              final name =
                                  user.userDetails.userName.capitalizeFirst ??
                                      '';
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Offstage(
                                    offstage: user.isShowSuspension != true ||
                                        index == 0,
                                    child:
                                        IsmChatPickerIndexHeader(tag: susTag),
                                  ),
                                  IsmChatPickerRow(
                                    avatar: IsmChatImage.profile(
                                      user.userDetails.profileUrl,
                                      name: name,
                                      dimensions: 44,
                                    ),
                                    title: Text(name),
                                    subtitle: user.userDetails.userIdentifier,
                                    selected: user.isUserSelected,
                                    onTap: () =>
                                        controller.onGrouEligibleUserTap(index),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                ),
                if (controller.groupEligibleUser.selectedUsers.isNotEmpty)
                  const _SelectedUsers(),
              ],
            ),
          );
        },
      );
}

class _SelectedUsers extends StatelessWidget {
  const _SelectedUsers();

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) => IsmChatPickerSelectionBar(
          chips: [
            for (final selected in controller.groupEligibleUser.selectedUsers)
              IsmChatPickerChip(
                avatar: IsmChatImage.profile(
                  selected.userDetails.userProfileImageUrl,
                  name: selected.userDetails.userName,
                  dimensions: 48,
                ),
                label: selected.userDetails.userName,
                onRemove: () => controller.onGrouEligibleUserTap(
                  controller.groupEligibleUser.indexOf(selected),
                ),
              ),
          ],
          action: IsmChatPickerConfirmButton(
            icon: Icons.check_rounded,
            onPressed: () async {
              var memberIds = <String>[];
              for (var x in controller.groupEligibleUser) {
                if (x.isUserSelected == true) {
                  memberIds.add(x.userDetails.userId);
                }
              }
              IsmChatRoute.goBack<void>();
              await controller.addMembers(
                  isLoading: true, memberIds: memberIds);
            },
          ),
        ),
      );
}
