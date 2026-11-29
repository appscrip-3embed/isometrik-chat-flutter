import 'package:azlistview/azlistview.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Pick device contacts to send. Styled by [IsmChatPickerStyle].
class IsmChatContactView extends StatelessWidget {
  const IsmChatContactView({super.key});

  Future<void> _send(IsmChatPageController controller) async {
    IsmChatRoute.goBack();
    final allowed = await IsmChatProperties
        .chatPageProperties.messageAllowedConfig
        .shouldAllowOutboundSend(
      context:
          IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
      conversation: controller.conversation,
      customType: IsmChatCustomMessageType.contact,
      messageText: controller.chatInputController.text.trim(),
    );
    if (allowed) {
      controller.sendContact(
        conversationId: controller.conversation?.conversationId ?? '',
        userId: controller.conversation?.opponentDetails?.userId ?? '',
        contacts: controller.contactSelectedList.selectedContact
            .map((e) => e.contact)
            .toList(),
      );
    }
  }

  void _onContactTap(
    IsmChatPageController controller,
    int index,
    SelectedContact user,
  ) {
    if (!user.isConotactSelected &&
        controller.contactSelectedList.length >= 5) {
      IsmChatContextWidget.showDialogContext(
        content: const AlertDialog(
          title: Text('Alert message...'),
          content: Text('You can only share with up to 5 contacts'),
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
      controller.onSelectedContactTap(index, user);
    }
  }

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) {
          final picker = IsmChatPickerStyle.of(context);
          final tokens = picker.tokens;
          final headerTheme = IsmChatConfig.chatTheme.chatPageHeaderTheme;
          final barColor = headerTheme?.backgroundColor ??
              IsmChatConfig.chatTheme.primaryColor ??
              tokens.accent;
          final onBar = headerTheme?.iconColor ??
              IsmChatDesignTokens.foregroundFor(barColor);
          final selectedCount =
              controller.contactSelectedList.selectedContact.length;
          return Scaffold(
            backgroundColor: picker.background,
            appBar: IsmChatAppBar(
              title: controller.isSearchSelect
                  ? IsmChatInputField(
                      fillColor: onBar.withValues(alpha: .16),
                      controller: controller.textEditingController,
                      style: tokens.body.copyWith(color: onBar),
                      hint: IsmChatStrings.searchUser,
                      hintStyle: tokens.body
                          .copyWith(color: onBar.withValues(alpha: .7)),
                      cursorColor: onBar,
                      borderRadius: 12,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      onChanged: (value) {
                        controller.onContactSearch(value);
                      },
                    )
                  : Text(
                      selectedCount == 0
                          ? IsmChatStrings.contactsToSend
                          : '${IsmChatStrings.contactsToSend} ($selectedCount)',
                      style:
                          headerTheme?.titleStyle ?? IsmChatStyles.w600White18,
                    ),
              action: [
                IconButton(
                  onPressed: () {
                    if (controller.isSearchSelect) {
                      controller.setContatWithSelectedContact();
                    }
                    controller.isSearchSelect = !controller.isSearchSelect;
                    controller.textEditingController.clear();
                  },
                  icon: Icon(
                    controller.isSearchSelect
                        ? Icons.clear_rounded
                        : Icons.search_rounded,
                    color: onBar,
                  ),
                )
              ],
            ),
            body: controller.contactList.isEmpty
                ? controller.isLoadingContact
                    ? IsmChatEmptyState(
                        icon: Icons.contacts_outlined,
                        title: IsmChatStrings.noContact,
                        titleStyle: picker.emptyStyle,
                      )
                    : const IsmChatLoadingDialog()
                : Column(
                    children: [
                      Expanded(
                        child: AzListView(
                          data: controller.contactList,
                          itemCount: controller.contactList.length,
                          indexHintBuilder: picker.indexHint,
                          indexBarMargin: IsmChatDimens.edgeInsets10,
                          indexBarData: SuspensionUtil.getTagIndexList(
                            controller.contactList,
                          ),
                          indexBarHeight: IsmChatDimens.percentHeight(5),
                          indexBarWidth: IsmChatDimens.forty,
                          indexBarItemHeight: IsmChatDimens.twenty,
                          indexBarOptions: picker.indexBarOptions,
                          itemBuilder: (_, int index) {
                            var searchText =
                                controller.textEditingController.text;
                            var user = controller.contactList[index];
                            var subTitle = user.contact.phones.first.number;
                            var susTag = user.getSuspensionTag();
                            // displayName is nullable in flutter_contacts 2.x.
                            final displayName = user.contact.safeDisplayName;
                            if (!displayName.didMatch(searchText)) {
                              return const SizedBox.shrink();
                            }

                            var before = displayName.substring(
                              0,
                              displayName.toLowerCase().indexOf(
                                    searchText.toLowerCase(),
                                  ),
                            );
                            var match = displayName.substring(before.length,
                                (before.length) + searchText.length);
                            var after = displayName
                                .substring((before.length) + (match.length));

                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Offstage(
                                  offstage: user.isShowSuspension != true,
                                  child: IsmChatPickerIndexHeader(tag: susTag),
                                ),
                                IsmChatPickerRow(
                                  avatar: IsmChatImage.profile(
                                    user.contact.avatarBytesString,
                                    name: displayName,
                                    isNetworkImage: false,
                                    isBytes: true,
                                    dimensions: 44,
                                  ),
                                  title: Text.rich(
                                    TextSpan(
                                      text: before,
                                      children: [
                                        TextSpan(
                                          text: match,
                                          style: TextStyle(
                                            color: tokens.accent,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        TextSpan(text: after),
                                      ],
                                    ),
                                  ),
                                  subtitle: subTitle,
                                  selected: user.isConotactSelected,
                                  onTap: () =>
                                      _onContactTap(controller, index, user),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      if (controller.contactSelectedList.isNotEmpty)
                        IsmChatPickerSelectionBar(
                          chips: [
                            for (var index = 0;
                                index < controller.contactSelectedList.length;
                                index++)
                              IsmChatPickerChip(
                                avatar: IsmChatImage.profile(
                                  controller.contactSelectedList[index].contact
                                      .avatarBytesString,
                                  name: controller.contactSelectedList[index]
                                      .contact.safeDisplayName,
                                  isNetworkImage: false,
                                  isBytes: true,
                                  dimensions: 48,
                                ),
                                label: controller.contactSelectedList[index]
                                    .contact.safeDisplayName,
                                onRemove: () {
                                  controller.onSelectedContactTap(
                                    controller.contactList.indexOf(
                                      controller
                                          .contactList.selectedContact[index],
                                    ),
                                    controller.contactSelectedList[index],
                                  );
                                },
                              ),
                          ],
                          action: IsmChatPickerConfirmButton(
                            icon: Icons.send_rounded,
                            onPressed: () => _send(controller),
                          ),
                        ),
                    ],
                  ),
          );
        },
      );
}
