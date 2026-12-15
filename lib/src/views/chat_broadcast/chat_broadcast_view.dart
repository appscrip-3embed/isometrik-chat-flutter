import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Broadcast list (Settings → Broadcast List, or in-app menu).
///
/// Uses a [StatefulWidget] shell so the list API always runs when the route
/// opens. Relying only on [GetX] `initState` missed loads when
/// [IsmChatBroadcastController] was already registered (e.g. from broadcast chat).
class IsmChatBroadCastView extends StatefulWidget {
  const IsmChatBroadCastView({super.key});

  @override
  State<IsmChatBroadCastView> createState() => _IsmChatBroadCastViewState();
}

class _IsmChatBroadCastViewState extends State<IsmChatBroadCastView> {
  @override
  void initState() {
    super.initState();
    IsmChatUtility.doLater(_loadBroadcastList);
  }

  Future<void> _loadBroadcastList() async {
    if (!Get.isRegistered<IsmChatBroadcastController>()) {
      IsmChatBroadcastBinding().dependencies();
    }
    await Get.find<IsmChatBroadcastController>().openBroadcastList();
  }

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<IsmChatBroadcastController>()) {
      IsmChatBroadcastBinding().dependencies();
    }
    return GetX<IsmChatBroadcastController>(
      builder: (controller) => Scaffold(
        appBar: IsmChatAppBar(
          height: IsmChatDimens.fiftyFive,
          title: Text(
            IsmChatStrings.broadcastList,
            style: IsmChatConfig.chatTheme.chatPageHeaderTheme?.titleStyle ??
                IsmChatStyles.w600White18,
          ),
        ),
        body: controller.isApiCall
            ? const IsmChatLoadingDialog()
            : controller.broadcastList.isEmpty
                ? IsmChatPullToRefresh(
                    enablePullUp: false,
                    onRefresh: () =>
                        controller.getBroadCast(isShowLoader: false),
                    child: Center(
                      child: IsmIconAndText(
                        icon: Icons.supervised_user_circle_rounded,
                        text: IsmChatStrings.boradcastNotFound,
                      ),
                    ),
                  )
                : SlidableAutoCloseBehavior(
                    child: IsmChatPullToRefresh(
                      onRefresh: () =>
                          controller.getBroadCast(isShowLoader: false),
                      onLoading: () async {
                        final before = controller.broadcastList.length;
                        await controller.getBroadCast(
                          isShowLoader: false,
                          skip: before.pagination(),
                        );
                        return controller.broadcastList.length == before;
                      },
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: ClampingScrollPhysics(),
                        ),
                        itemCount: controller.broadcastList.length + 1,
                        itemBuilder: (_, index) {
                          if (index == controller.broadcastList.length) {
                            return const RefreshFooter();
                          }
                          var broadcast = controller.broadcastList[index];
                          var allMembers = broadcast.metaData?.membersDetail
                                  ?.map((e) => e.memberName)
                                  .toList() ??
                              [];
                          var members = allMembers.take(3).toList();
                          var remainingCount =
                              allMembers.length > 3 ? allMembers.length - 3 : 0;
                          return Slidable(
                            direction: Axis.horizontal,
                            closeOnScroll: true,
                            enabled: true,
                            startActionPane: ActionPane(
                              extentRatio: 0.3,
                              motion: const StretchMotion(),
                              children: [
                                SlidableAction(
                                  onPressed: (context) async {
                                    await Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            IsmChatEditBroadcastView(
                                          broadcast: broadcast,
                                        ),
                                      ),
                                    );
                                    await controller.getBroadCast(
                                      isShowLoader: false,
                                    );
                                  },
                                  flex: 1,
                                  backgroundColor: IsmChatColors.greenColor,
                                  foregroundColor: IsmChatColors.whiteColor,
                                  icon: Icons.border_color_outlined,
                                  label: IsmChatStrings.edit,
                                ),
                              ],
                            ),
                            endActionPane: ActionPane(
                              extentRatio: 0.3,
                              motion: const StretchMotion(),
                              children: [
                                SlidableAction(
                                  onPressed: (_) async {
                                    await controller.deleteBroadcast(
                                      groupcastId: broadcast.groupcastId ?? '',
                                      isloading: true,
                                    );
                                  },
                                  flex: 1,
                                  backgroundColor: IsmChatColors.redColor,
                                  foregroundColor: IsmChatColors.whiteColor,
                                  icon: Icons.delete_rounded,
                                  label: IsmChatStrings.delete,
                                ),
                              ],
                            ),
                            child: ListTile(
                              dense: true,
                              onTap: () async {
                                final membersForNavigation = broadcast
                                        .metaData?.membersDetail
                                        ?.map((e) => UserDetails(
                                            userId: e.memberId ?? '',
                                            userName: e.memberName ?? '',
                                            userIdentifier: '',
                                            userProfileImageUrl: ''))
                                        .toList() ??
                                    [];
                                IsmChatUtility.conversationController
                                    .goToBroadcastMessage(membersForNavigation,
                                        broadcast.groupcastId ?? '');
                              },
                              leading: Container(
                                height: IsmChatDimens.fifty,
                                width: IsmChatDimens.fifty,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: IsmChatConfig.chatTheme.primaryColor
                                      ?.applyIsmOpacity(.1),
                                ),
                                child: Icon(Icons.campaign_rounded),
                              ),
                              title: Text(
                                broadcast.groupcastTitle ==
                                        IsmChatStrings.defaultString
                                    ? '${IsmChatStrings.recipients} ${broadcast.membersCount ?? 0}'
                                        .toUpperCase()
                                    : broadcast.groupcastTitle ?? '',
                                maxLines: 1,
                                style: IsmChatStyles.w600Black14,
                              ),
                              subtitle: Text(
                                remainingCount > 0
                                    ? '${members.join(', ')} and $remainingCount more'
                                    : members.join(', '),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
      ),
    );
  }
}