import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import 'package:isometrik_chat_flutter/src/views/chat_page/widget/focus_reaction_bar.dart';

/// Resolved label / icon / row colors for [IsmChatFocusMenu] items.
class _FocusMenuItemStyle {
  const _FocusMenuItemStyle({
    required this.backgroundColor,
    required this.labelColor,
    required this.iconColor,
  });

  final Color backgroundColor;
  final Color labelColor;
  final Color iconColor;
}

/// Rounds only the top or bottom of a focus-menu row so the last item (often
/// [IsmChatFocusMenuType.delete]) fills the card through the bottom corners.
BorderRadius? _focusMenuItemBorderRadius(
  int index,
  int itemCount,
  BorderRadius menuRadius,
) {
  if (itemCount <= 0) return null;
  if (itemCount == 1) return menuRadius;
  if (index == 0) {
    return BorderRadius.only(
      topLeft: menuRadius.topLeft,
      topRight: menuRadius.topRight,
    );
  }
  if (index == itemCount - 1) {
    return BorderRadius.only(
      bottomLeft: menuRadius.bottomLeft,
      bottomRight: menuRadius.bottomRight,
    );
  }
  return null;
}

_FocusMenuItemStyle _focusMenuItemStyle(
  BuildContext context,
  IsmChatFocusMenuType item,
) {
  if (item == IsmChatFocusMenuType.delete) {
    return const _FocusMenuItemStyle(
      backgroundColor: IsmChatColors.redColor,
      labelColor: IsmChatColors.whiteColor,
      iconColor: IsmChatColors.whiteColor,
    );
  }

  final headerTheme = IsmChatConfig.chatTheme.chatPageHeaderTheme;
  final isDark = IsmChatThemeResolver.brightness(context) == Brightness.dark;
  return _FocusMenuItemStyle(
    backgroundColor: headerTheme?.popupBackgroundColor ??
        (isDark ? const Color(0xFF353535) : IsmChatColors.whiteColor),
    labelColor: headerTheme?.popupLableColor ??
        (isDark ? IsmChatColors.whiteColor : IsmChatColors.blackColor),
    iconColor: headerTheme?.iconColor ??
        (isDark ? IsmChatColors.whiteColor : IsmChatColors.blackColor),
  );
}

class IsmChatFocusMenu extends StatelessWidget {
  /// [pageController] must be supplied by [IsmChatPageController.showOverlay] /
  /// `showOverlayWeb` — do not resolve via [IsmChatUtility.chatPageController]
  /// in the constructor; GetX may unregister the controller while this route
  /// or overlay is still building (e.g. app [MaterialApp] rebuild).
  IsmChatFocusMenu(
    this.message, {
    super.key,
    required this.pageController,
    required this.animation,
    this.blur,
    this.blurBackgroundColor,
    this.anchorRect,
    this.preview,
  }) : canReact = IsmChatProperties.chatPageProperties.features
            .contains(IsmChatFeature.reaction);

  /// Where the message bubble sat in the chat list, in the navigator's
  /// coordinates. Mobile only: the preview opens in place when it fits.
  final Rect? anchorRect;

  /// Mobile only: drawn in place of the message bubble, for surfaces that do
  /// not render messages as bubbles (e.g. thread rows). Not interactive —
  /// taps on it dismiss the menu like taps on the backdrop.
  final Widget? preview;

  final double? blur;
  final Color? blurBackgroundColor;
  final IsmChatMessageModel message;
  final Animation<double> animation;
  final bool canReact;
  final IsmChatPageController pageController;

  /// Shuttle for the bubble [Hero] between the chat list and this menu.
  ///
  /// The flight is painted in the navigator overlay, outside any [Material],
  /// so a bubble that does not wrap itself in one (file bubbles, custom
  /// `messageBuilder` bubbles) would draw its [Text] with Flutter's fallback
  /// style: a yellow double underline. Set on both Heros so push and pop are
  /// covered.
  static Widget heroFlightShuttleBuilder(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) =>
      Material(
        type: MaterialType.transparency,
        child: (toHeroContext.widget as Hero).child,
      );

  int? _messageReversedIndexForGridPreview() {
    final allMessages = pageController.messages
        .where((msg) => msg.customType != IsmChatCustomMessageType.date)
        .toList();
    if (allMessages.isEmpty) return null;

    final chronologicalIndex = allMessages.indexWhere(
      (msg) => msg.key == message.key,
    );
    if (chronologicalIndex == -1) return null;

    // MessageBubble expects index from reversed list.
    return allMessages.length - 1 - chronologicalIndex;
  }

  @override
  Widget build(BuildContext context) => IsmChatResponsive.isWeb(context)
      ? IsmChatTapHandler(
          onTap: pageController.closeOverlay,
          child: Padding(
            padding: IsmChatDimens.edgeInsets8,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: message.sentByMe
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                if (canReact && !pageController.isBroadcast)
                  _FocusAnimationBuilder(
                    animation: animation,
                    child: ReactionGrid(message),
                  ),
                IsmChatDimens.boxHeight8,
                _FocusAnimationBuilder(
                  animation: animation,
                  child: Container(
                    width: IsmChatConfig.chatTheme.chatPageTheme
                            ?.messgaeFocusedTheme?.width ??
                        IsmChatDimens.oneHundredSeventy,
                    decoration: IsmChatConfig.chatTheme.chatPageTheme
                            ?.messgaeFocusedTheme?.decoration ??
                        BoxDecoration(
                          border: Border.all(
                            color: IsmChatColors.blackColor,
                          ),
                          borderRadius:
                              BorderRadius.circular(IsmChatDimens.sixteen),
                        ),
                    child: ClipRRect(
                      borderRadius: IsmChatConfig.chatTheme.chatPageTheme
                              ?.messgaeFocusedTheme?.decoration?.borderRadius ??
                          BorderRadius.circular(IsmChatDimens.sixteen),
                      clipBehavior: Clip.antiAlias,
                      child: GetBuilder<IsmChatPageController>(
                          tag: IsmChat.i.chatPageTag,
                          builder: (controller) {
                            final menuItems = message.focusMenuList;
                            final menuRadius = BorderRadius.circular(
                              IsmChatDimens.sixteen,
                            );
                            return ListView.builder(
                                padding: EdgeInsets.zero,
                                itemCount: menuItems.length,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemBuilder: (_, index) {
                                  var item = menuItems[index];
                                  final itemStyle =
                                      _focusMenuItemStyle(context, item);
                                  return IsmChatTapHandler(
                                    onTap: () async {
                                      if (!context.mounted) return;
                                      controller.closeOverlay();
                                      try {
                                        await controller.onMenuItemSelected(
                                          item,
                                          message,
                                          context,
                                        );
                                      } catch (e, st) {
                                        IsmChatLog.error(
                                          'Focus menu action failed: $e',
                                          st,
                                        );
                                      }
                                    },
                                    child: Container(
                                      height: IsmChatConfig
                                              .chatTheme
                                              .chatPageTheme
                                              ?.messgaeFocusedTheme
                                              ?.hight ??
                                          IsmChatDimens.forty,
                                      padding: IsmChatDimens.edgeInsets16_0,
                                      decoration: BoxDecoration(
                                        color: itemStyle.backgroundColor,
                                        borderRadius:
                                            _focusMenuItemBorderRadius(
                                          index,
                                          menuItems.length,
                                          menuRadius,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              message.focusMenuLabel(item),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              softWrap: false,
                                              style: IsmChatStyles.w400Black12
                                                  .copyWith(
                                                fontSize: IsmChatConfig
                                                    .chatTheme
                                                    .chatPageTheme
                                                    ?.messgaeFocusedTheme
                                                    ?.fontSize,
                                                color: itemStyle.labelColor,
                                              ),
                                            ),
                                          ),
                                          IsmChatDimens.boxWidth8,
                                          Icon(
                                            item.icon,
                                            color: itemStyle.iconColor,
                                            size: IsmChatConfig
                                                .chatTheme
                                                .chatPageTheme
                                                ?.messgaeFocusedTheme
                                                ?.iconSize,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              );
                          }),
                    ),
                  ),
                ),
              ],
            ),
          ),
        )
      : IsmChatTapHandler(
          onTap: () {
            if (IsmChatResponsive.isWeb(context)) {
              pageController.closeOverlay();
            } else {
              Navigator.pop(context);
            }
          },
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Builder(
              builder: (context) {
                // Edge-to-edge Android often reports MediaQuery.padding.bottom
                // as 0; use viewPadding (same pattern as EmojiBoard) so Delete
                // stays above the system navigation bar.
                final padding = MediaQuery.paddingOf(context);
                final overlayStyle = IsmChatFocusOverlayStyle.of(context);
                final insets = EdgeInsets.only(
                  left: padding.left,
                  top: padding.top + IsmChatDimens.eight,
                  right: padding.right,
                  bottom: MediaQuery.viewPaddingOf(context).bottom +
                      IsmChatDimens.eight,
                );
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    _FocusBarrier(
                      sigma: blur ?? overlayStyle.barrierBlur,
                      color: blurBackgroundColor?.applyIsmOpacity(0.5) ??
                          overlayStyle.barrier,
                    ),
                    Padding(
                      padding: insets,
                      child: CustomMultiChildLayout(
                        delegate: _FocusMenuLayoutDelegate(
                          sentByMe: message.sentByMe,
                          anchor: anchorRect?.shift(
                            Offset(-insets.left, -insets.top),
                          ),
                        ),
                        children: [
                          if (canReact && !pageController.isBroadcast)
                            LayoutId(
                              id: _FocusMenuSlot.reactions,
                              child: _FocusAnimationBuilder(
                                animation: animation,
                                alignment: message.sentByMe
                                    ? Alignment.bottomRight
                                    : Alignment.bottomLeft,
                                child: IsmChatFocusReactionBar(
                                  message: message,
                                  pageController: pageController,
                                  animation: animation,
                                ),
                              ),
                            ),
                          LayoutId(
                            id: _FocusMenuSlot.message,
                            // Clips a message taller than the space under the
                            // reactions; the menu covers its lower part.
                            child: SingleChildScrollView(
                              primary: false,
                              physics: const NeverScrollableScrollPhysics(),
                              child: preview != null
                                  ? IgnorePointer(child: preview)
                                  : Hero(
                                    tag: message,
                                    flightShuttleBuilder: heroFlightShuttleBuilder,
                                    child: IsmChatProperties
                                            .chatPageProperties.messageBuilder
                                            ?.call(context, message,
                                                message.customType!, false) ??
                                        MessageBubble(
                                          message: message,
                                          showMessageInCenter: false,
                                          index:
                                              _messageReversedIndexForGridPreview(),
                                        ),
                                  ),
                            ),
                          ),
                          LayoutId(
                            id: _FocusMenuSlot.menu,
                            child: _FocusAnimationBuilder(
                              animation: animation,
                              alignment: message.sentByMe
                                  ? Alignment.topRight
                                  : Alignment.topLeft,
                              child: _buildMobileMenu(context, overlayStyle),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );

  /// WhatsApp order for the main group; anything not listed keeps its
  /// relative order before Delete.
  static const _menuPrimaryOrder = [
    IsmChatFocusMenuType.reply,
    IsmChatFocusMenuType.replyInThread,
    IsmChatFocusMenuType.forward,
    IsmChatFocusMenuType.copy,
    IsmChatFocusMenuType.edit,
    IsmChatFocusMenuType.info,
    IsmChatFocusMenuType.save,
    IsmChatFocusMenuType.markUnread,
    IsmChatFocusMenuType.delete,
  ];

  /// Shown under a divider, like WhatsApp's "More…" section. Empty since
  /// Select moved into Forward / Delete.
  static const _menuSecondary = <IsmChatFocusMenuType>[];

  Widget _buildMobileMenu(
    BuildContext context,
    IsmChatFocusOverlayStyle style,
  ) {
    final focusedTheme =
        IsmChatConfig.chatTheme.chatPageTheme?.messgaeFocusedTheme;
    final width = focusedTheme?.width ??
        math.min(250.0, MediaQuery.sizeOf(context).width - 32);
    return IsmChatFrostedSurface(
      color: IsmChatFocusOverlayStyle.frosted(
        style.menuBackground,
        isCustom: style.isMenuBackgroundCustom,
      ),
      borderRadius: style.menuRadius,
      shadow: style.shadow,
      child: SizedBox(
        width: width,
        child: Material(
          type: MaterialType.transparency,
          child: GetBuilder<IsmChatPageController>(
            tag: IsmChat.i.chatPageTag,
            builder: (controller) {
              final items = message.focusMenuList;
              int rank(IsmChatFocusMenuType item) {
                final index = _menuPrimaryOrder.indexOf(item);
                return index == -1 ? _menuPrimaryOrder.length - 1 : index;
              }

              final primary = items
                  .where((item) => !_menuSecondary.contains(item))
                  .toList()
                ..sort((a, b) {
                  final byRank = rank(a).compareTo(rank(b));
                  return byRank != 0
                      ? byRank
                      : items.indexOf(a).compareTo(items.indexOf(b));
                });
              final secondary =
                  items.where((item) => _menuSecondary.contains(item)).toList();

              Widget row(IsmChatFocusMenuType item) => _FocusMenuRow(
                    label: message.focusMenuLabel(item),
                    icon: item.icon,
                    color: item == IsmChatFocusMenuType.delete
                        ? style.destructive
                        : null,
                    style: style,
                    height: focusedTheme?.hight ?? 46,
                    iconSize: focusedTheme?.iconSize ?? 22,
                    onTap: () => _onMobileItemTap(context, controller, item),
                  );

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...primary.map(row),
                    if (primary.isNotEmpty && secondary.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        child: Divider(
                          height: 0.5,
                          thickness: 0.5,
                          color: style.divider,
                        ),
                      ),
                    ...secondary.map(row),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _onMobileItemTap(
    BuildContext context,
    IsmChatPageController controller,
    IsmChatFocusMenuType item,
  ) async {
    // Menu route context is disposed after pop — never use it for follow-up
    // UI. Dismiss first, then run the action on the app navigator context.
    if (!context.mounted) {
      return;
    }
    Navigator.of(context).pop();
    controller.closeOverlay();
    await WidgetsBinding.instance.endOfFrame;
    final safeContext =
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context;
    if (!safeContext.mounted) {
      return;
    }
    try {
      await controller.onMenuItemSelected(
        item,
        message,
        safeContext,
      );
    } catch (e, st) {
      IsmChatLog.error('Focus menu action failed: $e', st);
    }
  }
}

/// One row of the mobile context menu: leading icon, then the label.
class _FocusMenuRow extends StatelessWidget {
  const _FocusMenuRow({
    required this.label,
    required this.icon,
    required this.style,
    required this.height,
    required this.iconSize,
    required this.onTap,
    this.color,
  });

  final String label;
  final IconData icon;
  final IsmChatFocusOverlayStyle style;
  final double height;
  final double iconSize;
  final VoidCallback onTap;

  /// Overrides both label and icon color (e.g. destructive Delete).
  final Color? color;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: style.pressed,
        hoverColor: style.pressed,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Icon(icon, size: iconSize, color: color ?? style.icon),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style: style.labelStyle.copyWith(
                      color: color ?? style.label,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

enum _FocusMenuSlot { reactions, message, menu }

/// WhatsApp-style placement for the mobile long-press overlay.
///
/// - Everything fits: the message stays where it sat in the list (or is
///   centered when that position is unknown), reactions just above it, the
///   menu just below; the group shifts only as far as needed to stay on screen.
/// - Too tall (e.g. a 3:4 photo with a caption): reactions pin to the top, the
///   message sits right under them, and the menu pins to the bottom, drawn over
///   the lower part of the message.
///
/// Reactions and menu are never pushed off screen, so nothing has to scroll.
class _FocusMenuLayoutDelegate extends MultiChildLayoutDelegate {
  _FocusMenuLayoutDelegate({required this.sentByMe, this.anchor});

  final bool sentByMe;

  /// The message's rect in the chat list, in this layout's coordinates.
  final Rect? anchor;

  static const double _gap = 8;
  static const double _edge = 8;

  @override
  void performLayout(Size size) {
    final sideMaxWidth = math.max(0.0, size.width - 2 * _edge);

    var reactionSize = Size.zero;
    var reactionBlock = 0.0;
    if (hasChild(_FocusMenuSlot.reactions)) {
      reactionSize = layoutChild(
        _FocusMenuSlot.reactions,
        BoxConstraints(maxWidth: sideMaxWidth),
      );
      reactionBlock = reactionSize.height + _gap;
    }

    final menuSize = layoutChild(
      _FocusMenuSlot.menu,
      BoxConstraints(maxWidth: sideMaxWidth),
    );
    final menuBlock = _gap + menuSize.height;

    // Capped so a tall message can never push the reactions off the top.
    final messageSize = layoutChild(
      _FocusMenuSlot.message,
      BoxConstraints(
        maxWidth: size.width,
        maxHeight: math.max(0.0, size.height - reactionBlock),
      ),
    );

    final double messageTop;
    final double menuTop;
    final slack = size.height - reactionBlock - messageSize.height - menuBlock;
    if (slack >= 0) {
      messageTop = (anchor?.top ?? reactionBlock + slack / 2)
          .clamp(reactionBlock, reactionBlock + slack)
          .toDouble();
      menuTop = messageTop + messageSize.height + _gap;
    } else {
      messageTop = reactionBlock;
      menuTop = math.max(0.0, size.height - menuSize.height);
    }

    final messageLeft = (anchor?.left ??
            (sentByMe ? size.width - _edge - messageSize.width : _edge))
        .clamp(0.0, math.max(0.0, size.width - messageSize.width))
        .toDouble();
    positionChild(_FocusMenuSlot.message, Offset(messageLeft, messageTop));

    if (hasChild(_FocusMenuSlot.reactions)) {
      positionChild(
        _FocusMenuSlot.reactions,
        Offset(
          _sideLeft(size, reactionSize.width, messageLeft, messageSize.width),
          messageTop - reactionBlock,
        ),
      );
    }
    positionChild(
      _FocusMenuSlot.menu,
      Offset(
        _sideLeft(size, menuSize.width, messageLeft, messageSize.width),
        menuTop,
      ),
    );
  }

  /// Lines a [width]-wide child up with the message's outer edge, keeping it
  /// [_edge] away from the screen sides.
  double _sideLeft(
    Size size,
    double width,
    double messageLeft,
    double messageWidth,
  ) {
    final left = sentByMe ? messageLeft + messageWidth - width : messageLeft;
    return left
        .clamp(_edge, math.max(_edge, size.width - _edge - width))
        .toDouble();
  }

  @override
  bool shouldRelayout(_FocusMenuLayoutDelegate oldDelegate) =>
      oldDelegate.sentByMe != sentByMe || oldDelegate.anchor != anchor;
}

class _FocusAnimationBuilder extends StatelessWidget {
  const _FocusAnimationBuilder({
    required this.animation,
    required this.child,
    this.alignment = Alignment.center,
  });

  final Animation<double> animation;
  final Widget child;

  /// Point the child grows from (e.g. the corner nearest the message).
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: animation.drive(Tween<double>(begin: .85, end: 1)),
          alignment: alignment,
          child: child,
        ),
      );
}

/// Dim scrim behind the focused message. Blur is only applied when the host
/// sets a positive sigma, so the default matches SDK popups.
class _FocusBarrier extends StatelessWidget {
  const _FocusBarrier({required this.sigma, required this.color});

  final double sigma;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scrim = ColoredBox(color: color);
    if (sigma <= 0) return scrim;
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: scrim,
    );
  }
}
