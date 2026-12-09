import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/focus_reaction_bar.dart';

/// WhatsApp-style multi-select bar that replaces the composer while messages
/// are selected.
///
/// Its action comes from the long-press item that started selection
/// ([IsmChatPageController.messageSelectionAction]):
/// - forward: `[forward]  N Selected  [share]`
/// - delete:  `[delete]   N Selected`
///
/// Colors follow the long-press menu ([IsmChatFocusOverlayStyle]), so hosts
/// theme it through [IsmChatFocusedMessageTheme].
class IsmChatMessageSelectionBar extends StatelessWidget {
  const IsmChatMessageSelectionBar({super.key});

  static const double _height = 56;

  @override
  Widget build(BuildContext context) {
    final controller = IsmChatUtility.chatPageController;
    final style = IsmChatFocusOverlayStyle.of(context);
    final enabledColor = style.label;
    final disabledColor = enabledColor.applyIsmOpacity(.3);
    final canShare = !kIsWeb;

    Widget action({
      required IconData icon,
      required String tooltip,
      required bool enabled,
      required VoidCallback onTap,
      Color? color,
    }) =>
        IconButton(
          tooltip: tooltip,
          onPressed: enabled ? onTap : null,
          icon: Icon(
            icon,
            size: 26,
            color: enabled ? (color ?? enabledColor) : disabledColor,
          ),
        );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: IsmChatFrostedSurface(
          color: IsmChatFocusOverlayStyle.frosted(
            style.menuBackground,
            isCustom: style.isMenuBackgroundCustom,
          ),
          borderRadius: BorderRadius.circular(_height / 2),
          shadow: style.shadow,
          child: SizedBox(
            height: _height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Obx(() {
                final count = controller.selectedMessage.length;
                final label = Text(
                  IsmChatStrings.nSelected(count),
                  style: style.labelStyle.copyWith(
                    fontSize: 18,
                    color: enabledColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                );
                if (controller.messageSelectionAction ==
                    IsmChatMessageSelectionAction.forward) {
                  return Row(
                    children: [
                      action(
                        icon: Icons.shortcut_rounded,
                        tooltip: IsmChatStrings.focusMenuForward,
                        enabled: controller.canForwardSelection,
                        onTap: () => controller.forwardSelectedMessages(
                          IsmChatConfig.kNavigatorKey.currentContext ?? context,
                        ),
                      ),
                      Expanded(child: Center(child: label)),
                      if (canShare)
                        action(
                          icon: Icons.ios_share_rounded,
                          tooltip: MaterialLocalizations.of(context)
                              .shareButtonLabel,
                          enabled: controller.canForwardSelection,
                          onTap: controller.shareSelectedMessages,
                        )
                      else
                        const SizedBox(width: 48),
                    ],
                  );
                }
                return Row(
                  children: [
                    action(
                      icon: Icons.delete_outline_rounded,
                      tooltip: IsmChatStrings.delete,
                      enabled: count > 0,
                      color: style.destructive,
                      onTap: controller.deleteSelectedMessages,
                    ),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(end: 16),
                          child: label,
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
