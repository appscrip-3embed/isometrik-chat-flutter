import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Chat page header while in-chat message search is open: a search field
/// and a close button (WhatsApp style). See
/// [IsmChatPageController.startMessageSearch].
class IsmChatMessageSearchHeader extends StatelessWidget
    implements PreferredSizeWidget {
  const IsmChatMessageSearchHeader({super.key});

  @override
  Size get preferredSize => Size.fromHeight(IsmChatDimens.appBarHeight);

  @override
  Widget build(BuildContext context) {
    final controller = IsmChatUtility.chatPageController;
    final headerTheme = IsmChatConfig.chatTheme.chatPageHeaderTheme;
    final searchFieldTheme =
        IsmChatThemeResolver.searchTextFieldFromConfig(context);
    final tokens = IsmChatDesignTokens.of(context);
    final hostField = IsmChatThemeResolver.hasCustomSearchTextFieldTheme;

    final barColor = headerTheme?.backgroundColor ??
        IsmChatConfig.chatTheme.primaryColor ??
        IsmChatColors.primaryColorLight;
    final onBar =
        headerTheme?.iconColor ?? IsmChatDesignTokens.foregroundFor(barColor);
    final fieldColor = hostField
        ? searchFieldTheme.backgroundColor ?? onBar.withValues(alpha: .16)
        : onBar.withValues(alpha: .16);
    final inputStyle = hostField
        ? searchFieldTheme.inputTextStyle ?? tokens.body.copyWith(color: onBar)
        : tokens.body.copyWith(color: onBar);
    final hintStyle = hostField
        ? searchFieldTheme.hintTextStyle ??
            inputStyle.copyWith(color: onBar.withValues(alpha: .6))
        : inputStyle.copyWith(color: onBar.withValues(alpha: .6));
    final iconColor = onBar.withValues(alpha: .85);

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
            height: preferredSize.height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 40,
                      decoration: BoxDecoration(
                        color: fieldColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.only(left: 12, right: 4),
                      child: Row(
                        children: [
                          Icon(Icons.search_rounded,
                              color: iconColor, size: 22),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller:
                                  controller.messageSearchTextController,
                              focusNode: controller.messageSearchFocusNode,
                              style: inputStyle,
                              cursorColor: hostField
                                  ? searchFieldTheme.cursorColor ?? onBar
                                  : onBar,
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                isCollapsed: true,
                                border: InputBorder.none,
                                hintText: IsmChatStrings.searchMessagesHint,
                                hintStyle: hintStyle,
                              ),
                              onChanged: controller.onMessageSearchChanged,
                              onSubmitted: (value) {
                                controller.onMessageSearchSubmitted(value);
                                // Keep the keyboard (and the match bar on
                                // top of it) up, like WhatsApp.
                                controller.messageSearchFocusNode
                                    .requestFocus();
                              },
                            ),
                          ),
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable:
                                controller.messageSearchTextController,
                            builder: (_, value, __) => value.text.isEmpty
                                ? const SizedBox.shrink()
                                : IconButton(
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    tooltip: MaterialLocalizations.of(context)
                                        .deleteButtonTooltip,
                                    onPressed: () {
                                      controller.messageSearchTextController
                                          .clear();
                                      controller.onMessageSearchChanged('');
                                      controller.messageSearchFocusNode
                                          .requestFocus();
                                    },
                                    icon: Icon(
                                      Icons.cancel_rounded,
                                      color: iconColor,
                                      size: 20,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: fieldColor,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: IsmChatStrings.closeSearch,
                      onPressed: controller.closeMessageSearch,
                      icon: Icon(Icons.close_rounded, color: onBar),
                    ),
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
