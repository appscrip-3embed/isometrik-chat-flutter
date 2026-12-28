import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatOpenConversationView extends StatefulWidget {
  const IsmChatOpenConversationView({super.key});

  @override
  State<IsmChatOpenConversationView> createState() =>
      _IsmChatOpenConversationViewState();
}

class _IsmChatOpenConversationViewState
    extends State<IsmChatOpenConversationView> {
  var scrollController = ScrollController();
  final converstaionController = IsmChatUtility.conversationController;
  @override
  void initState() {
    super.initState();
    IsmChatUtility.doLater(() {
      converstaionController
          .intiPublicAndOpenConversation(IsmChatConversationType.open);
      scrollController.addListener(() {
        if (scrollController.offset.toInt() ==
            scrollController.position.maxScrollExtent.toInt()) {
          converstaionController.getPublicAndOpenConversation(
            conversationType: IsmChatConversationType.open.value,
            skip: converstaionController.publicAndOpenConversation.length
                .pagination(),
          );
        }
      });
    });
  }

  /// Whether the messages can be opened after the observer join call.
  ///
  /// Someone who already joined (a member, or an observer who never left) must
  /// still get in, although the server can reject the repeated join.
  bool _canOpenAfterJoin(
    IsmChatConversationModel conversation,
    IsmChatResponseModel? response,
  ) {
    final userId = IsmChatConfig.communicationConfig.userConfig.userId;
    if (conversation.members?.any((e) => e.userId == userId) ?? false) {
      return true;
    }
    if (response == null) return false;
    return !response.hasError ||
        const [400, 409, 422].contains(response.errorCode);
  }

  @override
  Widget build(BuildContext context) => GetX<IsmChatConversationsController>(
        tag: IsmChat.i.chatListPageTag,
        builder: (controller) => Scaffold(
          appBar: [
            IsmChatConversationPosition.tabBar,
            IsmChatConversationPosition.navigationBar
          ].contains(
                  IsmChatProperties.conversationProperties.conversationPosition)
              ? null
              : IsmChatAppBar(
                  height: IsmChatDimens.fiftyFive,
                  title: Text(
                    IsmChatStrings.openConversation,
                    style: IsmChatStyles.w600White18,
                  ),
                ),
          body: Column(
            children: [
              IsmChatUserListSearchBar(
                controller: controller.userSearchNameController,
                onChanged: (value) {
                  controller.debounce.run(() {
                    controller
                      ..publicAndOpenConversation.clear()
                      ..callApiOrNot = true
                      ..isLoadResponse = false
                      ..getPublicAndOpenConversation(
                        searchTag: value.trim().isNotEmpty ? value : null,
                        conversationType: IsmChatConversationType.open.value,
                      );
                  });
                },
                onClear: () {
                  controller
                    ..publicAndOpenConversation.clear()
                    ..callApiOrNot = true
                    ..isLoadResponse = false
                    ..getPublicAndOpenConversation(
                      conversationType: IsmChatConversationType.open.value,
                    );
                },
              ),
              Expanded(
                child: controller.publicAndOpenConversation.isEmpty
                    ? controller.isLoadResponse
                        ? Center(
                            child: Text(
                              IsmChatStrings.noConversationFound,
                              style: IsmChatStyles.w600Black16,
                            ),
                          )
                        : const IsmChatLoadingDialog()
                    : NotificationListener<ScrollNotification>(
                        onNotification: dismissKeyboardOnPickerScroll,
                        child: ListView.builder(
                          controller: scrollController,
                          itemCount: controller.publicAndOpenConversation.length,
                          itemBuilder: (_, index) {
                      var data = controller.publicAndOpenConversation[index];
                      return Column(
                        children: [
                          ListTile(
                            onTap: () async {
                              var response = await controller.joinObserver(
                                  conversationId: data.conversationId ?? '',
                                  isLoading: true);
                              if (_canOpenAfterJoin(data, response)) {
                                IsmChatProperties
                                    .conversationProperties.onChatTap
                                    ?.call(
                                        IsmChatConfig
                                                .kNavigatorKey.currentContext ??
                                            IsmChatConfig.context,
                                        data);
                                await controller.updateLocalConversation(data);

                                if (IsmChatResponsive.isWeb(IsmChatConfig
                                        .kNavigatorKey.currentContext ??
                                    IsmChatConfig.context)) {
                                  IsmChatRoute.goBack();

                                  if (!IsmChatUtility
                                      .chatPageControllerRegistered) {
                                    IsmChatPageBinding().dependencies();
                                  }
                                  controller.isRenderChatPageaScreen =
                                      IsRenderChatPageScreen
                                          .openChatMessagePage;
                                  final chatPagecontroller =
                                      IsmChatUtility.chatPageController;
                                  chatPagecontroller.messages.clear();
                                  chatPagecontroller.closeOverlay();
                                  // Defer initialization to allow UI to render first
                                  unawaited(Future.microtask(
                                      chatPagecontroller.startInit));
                                  chatPagecontroller.messages.add(
                                    IsmChatMessageModel(
                                      body: '',
                                      userName: IsmChatConfig
                                              .communicationConfig
                                              .userConfig
                                              .userName ??
                                          controller.userDetails?.userName ??
                                          '',
                                      customType:
                                          IsmChatCustomMessageType.observerJoin,
                                      sentAt:
                                          DateTime.now().millisecondsSinceEpoch,
                                      sentByMe: true,
                                    ),
                                  );
                                  chatPagecontroller.messages =
                                      chatPagecontroller.commonController
                                          .sortMessages(
                                    chatPagecontroller.messages,
                                  );
                                } else {
                                  if (!IsmChatUtility
                                      .chatPageControllerRegistered) {
                                    IsmChatPageBinding().dependencies();
                                  }
                                  // IsmChatOpenChatMessagePage does not load
                                  // messages itself. startInit waits a frame,
                                  // so the route is mounted before it writes.
                                  unawaited(IsmChatUtility.chatPageController
                                      .startInit());
                                  await IsmChatRoute.goToRoute(
                                    const IsmChatOpenChatMessagePage(),
                                  );
                                }
                              } else {
                                await IsmChatUtility.showErrorDialog(
                                  response?.userFacingApiErrorMessage() ??
                                      IsmChatStrings.errorGeneric,
                                );
                              }
                            },
                            leading: IsmChatImage.profile(
                              data.profileUrl,
                              name: data.chatName,
                            ),
                            title: Text(
                              data.chatName,
                              style: IsmChatStyles.w600Black14,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Icon(Icons.person_rounded),
                                Text(
                                  '${data.membersCount} members',
                                  style: IsmChatStyles.w400Black14,
                                )
                              ],
                            ),
                            trailing: Column(
                              mainAxisSize: MainAxisSize.max,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  width: IsmChatDimens.sixty,
                                  height: IsmChatDimens.twentyFive,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: IsmChatConfig.chatTheme.primaryColor,
                                    borderRadius: BorderRadius.circular(
                                        IsmChatDimens.ten),
                                  ),
                                  child: Text(
                                    'Open',
                                    style: IsmChatStyles.w500White14,
                                  ),
                                ),
                                IsmChatDimens.boxWidth4,
                                Text(
                                  data.createdAt?.toLastMessageTimeString ?? '',
                                  style: IsmChatStyles.w400Black12,
                                )
                              ],
                            ),
                          ),
                          const Divider(),
                        ],
                      );
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
}
