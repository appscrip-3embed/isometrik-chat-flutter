import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Admin actions for a group member (view info, make/revoke admin, remove).
///
/// Uses plain tap rows ([IsmChatSettingsTile]) — not [PopupMenuItem] — so taps
/// work reliably inside a [Dialog] (PopupMenuItem tries to [Navigator.pop] the
/// dialog route).
class IsmChatGroupAdminDialog extends StatelessWidget {
  const IsmChatGroupAdminDialog(
      {super.key, required this.user, this.isAdmin = false, this.groupName});

  final UserDetails user;
  final bool isAdmin;
  final String? groupName;

  Future<void> _closeDialogThen(Future<void> Function() action) async {
    IsmChatRoute.goBack();
    // Let the dialog route finish popping before running async controller work.
    await Future.delayed(const Duration(milliseconds: 100));
    await action();
  }

  @override
  Widget build(BuildContext context) {
    final dialogTheme = IsmChatThemeResolver.dialogFromConfig(context);
    final tokens = IsmChatDesignTokens.of(context);
    final displayName = user.userName.capitalizeFirst ?? user.userName;
    return Dialog(
      clipBehavior: Clip.antiAlias,
      backgroundColor: dialogTheme.backgroundColor,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: GetBuilder<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                child: Row(
                  children: [
                    IsmChatImage.profile(
                      user.profileUrl,
                      name: displayName,
                      dimensions: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        displayName,
                        style: tokens.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, thickness: .5, color: tokens.hairline),
              const SizedBox(height: 6),
              IsmChatSettingsTile(
                icon: Icons.person_outline_rounded,
                title: IsmChatStrings.viewInfo,
                onTap: () async {
                  await _closeDialogThen(() => controller.showUserDetails(
                        user,
                        fromMessagePage: false,
                      ));
                },
              ),
              IsmChatSettingsTile(
                icon: isAdmin
                    ? Icons.remove_moderator_outlined
                    : Icons.admin_panel_settings_outlined,
                title: isAdmin
                    ? IsmChatStrings.revokeAdmin
                    : IsmChatStrings.makeAdmin,
                onTap: () async {
                  final memberId = user.conversationMemberIdForApi;
                  await _closeDialogThen(() async {
                    if (isAdmin) {
                      await controller.removeAdmin(
                        memberId,
                        user.userName,
                      );
                    } else {
                      await controller.makeAdmin(
                        memberId,
                        user.userName,
                      );
                    }
                  });
                },
              ),
              IsmChatSettingsTile(
                icon: Icons.person_remove_outlined,
                title: IsmChatStrings.removeFromGroup,
                destructive: true,
                onTap: () async {
                  await _closeDialogThen(() async {
                    await IsmChatContextWidget.showDialogContext(
                      content: IsmChatAlertDialogBox(
                        title: IsmChatStrings.removeFromGroupConfirm(
                          name: displayName,
                          group: groupName ?? '',
                        ),
                        actionLabels: [IsmChatStrings.okay],
                        callbackActions: [
                          () => controller.removeMember(
                                user.conversationMemberIdForApi,
                              ),
                        ],
                      ),
                    );
                  });
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
