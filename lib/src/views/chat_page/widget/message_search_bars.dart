import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Chat page header while in-chat message search is open (WhatsApp style):
/// the conversation-list search bar ([IsmChatUserListSearchBar] with its
/// defaults, styled by [IsmChatThemeData.searchBarTheme]) as a pill, with a
/// filled clear button while it has text, and the same round close button as
/// multi-select ([IsmChatHeaderCloseButton]) next to it. See [IsmChatPageController.startMessageSearch].
class IsmChatMessageSearchHeader extends StatelessWidget
    implements PreferredSizeWidget {
  const IsmChatMessageSearchHeader({super.key});

  /// Same height as [IsmChatPageHeader], so opening search does not resize
  /// the message list.
  @override
  Size get preferredSize => Size.fromHeight(IsmChatPageHeader.barHeight());

  @override
  Widget build(BuildContext context) {
    final controller = IsmChatUtility.chatPageController;
    final headerTheme = IsmChatConfig.chatTheme.chatPageHeaderTheme;
    final searchTheme = IsmChatConfig.chatTheme.searchBarTheme;
    final fieldTheme = IsmChatThemeResolver.textFieldFromConfig(context);

    final barColor = headerTheme?.backgroundColor ??
        IsmChatConfig.chatTheme.primaryColor ??
        IsmChatColors.primaryColorLight;
    final iconColor = headerTheme?.iconColor ?? IsmChatColors.whiteColor;
    final barHeight = preferredSize.height;
    final fieldHeight = math.min(
      searchTheme?.height ?? 44,
      math.max(barHeight - 8, 0),
    ).toDouble();
    // Pill: corner radius is half the height.
    final fieldBorder = searchTheme?.border ??
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(fieldHeight / 2),
          borderSide: BorderSide(
            color: fieldTheme.borderColor ??
                IsmChatConfig.chatTheme.borderColor ??
                IsmChatColors.greyColor.applyIsmOpacity(.5),
          ),
        );

    final isLightBar = barColor.computeLuminance() > 0.5;
    final overlay =
        (headerTheme?.systemUiOverlayStyle ?? const SystemUiOverlayStyle())
            .copyWith(
      statusBarColor: Colors.transparent,
      statusBarBrightness: isLightBar ? Brightness.light : Brightness.dark,
      statusBarIconBrightness: isLightBar ? Brightness.dark : Brightness.light,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      sized: false,
      value: overlay,
      child: ColoredBox(
        color: barColor,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: barHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: IsmChatUserListSearchBar(
                      controller: controller.messageSearchTextController,
                      focusNode: controller.messageSearchFocusNode,
                      hintText: IsmChatStrings.searchMessagesHint,
                      height: fieldHeight,
                      border: fieldBorder,
                      padding: EdgeInsets.zero,
                      // WhatsApp: a filled ⓧ clears the text, the round
                      // button next to the field closes search.
                      clearIcon: Icons.cancel,
                      onClear: controller.messageSearchFocusNode.requestFocus,
                      // ▲ / ▼ in the match bar keep the keyboard up.
                      keepKeyboardOpen: true,
                      onChanged: controller.onMessageSearchChanged,
                      onSubmitted: (value) {
                        controller.onMessageSearchSubmitted(value);
                        // Keep the keyboard (and the match bar on top of
                        // it) up, like WhatsApp.
                        controller.messageSearchFocusNode.requestFocus();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Same button as the multi-select (forward) close.
                  IsmChatHeaderCloseButton(
                    color: iconColor,
                    background: barColor,
                    tooltip: IsmChatStrings.closeSearch,
                    onTap: controller.closeMessageSearch,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bar that replaces the composer during in-chat search: ▲ older / ▼ newer
/// match and "2 of 5 matches". Sits right above the keyboard.
class IsmChatMessageSearchNavBar extends StatelessWidget {
  const IsmChatMessageSearchNavBar({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = IsmChatUtility.chatPageController;
    final tokens = IsmChatDesignTokens.of(context);
    final composerTheme = IsmChatThemeResolver.textFieldFromConfig(context);
    final decoration =
        IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme?.decoration ??
            BoxDecoration(
              color: composerTheme.backgroundColor ?? tokens.surface,
              border: Border(top: BorderSide(color: tokens.hairline)),
            );
    final barTheme = IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme;
    final enabledColor =
        composerTheme.inputTextStyle?.color ?? tokens.textPrimary;
    final disabledColor = enabledColor.withValues(alpha: .3);
    final labelStyle = tokens.subhead;

    return DecoratedBox(
      decoration: decoration,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: barTheme?.textfieldInsets ??
              const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Obx(() {
            final total = controller.messageSearchMatches.length;
            final index = controller.activeMatchIndex;
            final query = controller.messageSearchQuery;
            final String label;
            if (query.isEmpty && !controller.isMessageSearchLoading) {
              label = '';
            } else if (controller.isMessageSearchLoading) {
              label = IsmChatStrings.searching;
            } else if (total == 0) {
              label = IsmChatStrings.searchNoResults;
            } else {
              label = IsmChatStrings.searchMatchesCount(
                index < 0 ? 0 : index + 1,
                controller.messageSearchHasMore ? '$total+' : '$total',
              );
            }
            final canOlder = !controller.isMessageSearchLoading &&
                controller.canGoToOlderMatch;
            final canNewer = !controller.isMessageSearchLoading &&
                controller.canGoToNewerMatch;
            return Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.surfaceMuted,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: IsmChatStrings.searchOlderMatch,
                        onPressed: canOlder ? controller.goToOlderMatch : null,
                        icon: Icon(
                          Icons.keyboard_arrow_up_rounded,
                          size: 28,
                          color: canOlder ? enabledColor : disabledColor,
                        ),
                      ),
                      IconButton(
                        tooltip: IsmChatStrings.searchNewerMatch,
                        onPressed: canNewer ? controller.goToNewerMatch : null,
                        icon: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 28,
                          color: canNewer ? enabledColor : disabledColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    label,
                    style: labelStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (controller.isJumpingToMatch ||
                    controller.isMessageSearchLoading)
                  SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: tokens.accent,
                    ),
                  ),
              ],
            );
          }),
        ),
      ),
    );
  }
}
