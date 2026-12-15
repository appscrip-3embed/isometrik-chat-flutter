import 'dart:math' as math;
import 'dart:ui';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Resolved colors for the mobile long-press overlay ([IsmChatFocusMenu]).
///
/// Order: [IsmChatFocusedMessageTheme] → the header popup colors hosts
/// already used for this menu → [IsmChatDesignTokens].
class IsmChatFocusOverlayStyle {
  IsmChatFocusOverlayStyle._({
    required this.isDark,
    required this.menuBackground,
    required this.isMenuBackgroundCustom,
    required this.label,
    required this.icon,
    required this.destructive,
    required this.divider,
    required this.pressed,
    required this.menuRadius,
    required this.reactionBarBackground,
    required this.isReactionBarCustom,
    required this.reactionSelected,
    required this.plusIcon,
    required this.barrier,
    required this.barrierBlur,
    required this.labelStyle,
  });

  factory IsmChatFocusOverlayStyle.of(BuildContext context) {
    final tokens = IsmChatDesignTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final focused = IsmChatConfig.chatTheme.chatPageTheme?.messgaeFocusedTheme;
    final header = IsmChatConfig.chatTheme.chatPageHeaderTheme;
    final customMenuBackground =
        focused?.menuBackgroundColor ?? header?.popupBackgroundColor;
    final label = focused?.menuLabelColor ??
        header?.popupLableColor ??
        tokens.textPrimary;
    return IsmChatFocusOverlayStyle._(
      isDark: isDark,
      menuBackground: customMenuBackground ??
          (isDark ? const Color(0xFF252527) : tokens.surface),
      isMenuBackgroundCustom: customMenuBackground != null,
      label: label,
      icon: focused?.menuIconColor ?? header?.iconColor ?? label,
      destructive: focused?.destructiveColor ?? tokens.danger,
      divider: focused?.dividerColor ?? tokens.hairline,
      pressed: tokens.textPrimary.applyIsmOpacity(isDark ? .10 : .06),
      menuRadius:
          focused?.menuBorderRadius ?? BorderRadius.circular(_menuRadius),
      reactionBarBackground: focused?.reactionBarBackgroundColor ??
          (isDark ? const Color(0xFF252527) : tokens.surface),
      isReactionBarCustom: focused?.reactionBarBackgroundColor != null,
      reactionSelected: focused?.reactionSelectedColor ??
          (isDark ? const Color(0xFF3A3A3C) : const Color(0xFFE9E9EE)),
      plusIcon: tokens.textSecondary,
      // Same dim scrim as SDK popups; no blur unless the host opts in.
      barrier: focused?.barrierColor ??
          IsmChatThemeResolver.dialogFromConfig(context).barrierColor,
      barrierBlur: focused?.barrierBlur ?? 0,
      labelStyle: tokens.body.copyWith(
        fontSize: focused?.fontSize ?? 16,
        fontWeight: FontWeight.w400,
        height: 1.2,
      ),
    );
  }

  static const double _menuRadius = 22;

  /// Translucency of the default frosted surfaces. Host colors are used as-is.
  static const double frostedOpacity = .9;

  /// Blur behind the frosted menu and reaction bar.
  static const double frostSigma = 24;

  final bool isDark;
  final Color menuBackground;
  final bool isMenuBackgroundCustom;
  final Color label;
  final Color icon;
  final Color destructive;
  final Color divider;
  final Color pressed;
  final BorderRadius menuRadius;
  final Color reactionBarBackground;
  final bool isReactionBarCustom;
  final Color reactionSelected;
  final Color plusIcon;
  final Color barrier;
  final double barrierBlur;
  final TextStyle labelStyle;

  /// Soft floating shadow shared by the menu and the reaction bar.
  List<BoxShadow> get shadow => [
        BoxShadow(
          color: IsmChatColors.blackColor.applyIsmOpacity(isDark ? .45 : .14),
          blurRadius: 28,
          offset: const Offset(0, 10),
        ),
      ];

  /// [color] made translucent when it is an SDK default, so the frost shows.
  static Color frosted(Color color, {required bool isCustom}) =>
      isCustom ? color : color.applyIsmOpacity(frostedOpacity);
}

/// Frosted, rounded surface with a floating shadow.
class IsmChatFrostedSurface extends StatelessWidget {
  const IsmChatFrostedSurface({
    super.key,
    required this.color,
    required this.borderRadius,
    required this.shadow,
    required this.child,
  });

  final Color color;
  final BorderRadius borderRadius;
  final List<BoxShadow> shadow;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: shadow,
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: IsmChatFocusOverlayStyle.frostSigma,
              sigmaY: IsmChatFocusOverlayStyle.frostSigma,
            ),
            child: ColoredBox(color: color, child: child),
          ),
        ),
      );
}

/// WhatsApp-style reaction pill for the mobile long-press overlay.
///
/// Shows as many quick reactions as fit (up to seven) plus a "+" that
/// expands the pill to every reaction the SDK supports.
class IsmChatFocusReactionBar extends StatefulWidget {
  const IsmChatFocusReactionBar({
    super.key,
    required this.message,
    required this.pageController,
    required this.animation,
  });

  final IsmChatMessageModel message;
  final IsmChatPageController pageController;

  /// Route animation; drives the staggered emoji pop-in.
  final Animation<double> animation;

  @override
  State<IsmChatFocusReactionBar> createState() =>
      _IsmChatFocusReactionBarState();
}

class _IsmChatFocusReactionBarState extends State<IsmChatFocusReactionBar> {
  static const int _maxQuick = 7;
  static const double _cell = 44;
  static const double _padding = 6;
  static const double _height = _cell + _padding * 2;

  bool _expanded = false;

  /// Emoji names (see [IsmChatEmoji.emojiKeyword]) the current user already
  /// reacted with on this message.
  Set<String> _myReactionNames() {
    final userId = IsmChatConfig.communicationConfig.userConfig.userId;
    if (userId.isEmpty) return const {};
    return {
      for (final reaction in widget.message.reactions ?? const [])
        if (reaction.userIds.contains(userId))
          if (IsmChatEmoji.tryFromValue(reaction.emojiKey) case final emoji?)
            emoji.emojiKeyword,
    };
  }

  void _onSelected(Emoji emoji) {
    IsmChatRoute.goBack();
    widget.pageController
      ..closeOverlay()
      ..addReacton(
        reaction: Reaction(
          reactionType: IsmChatEmoji.fromEmoji(emoji),
          messageId: widget.message.messageId ?? '',
          conversationId:
              widget.pageController.conversation?.conversationId ?? '',
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final reactions = widget.pageController.reactions;
    if (reactions.isEmpty) return const SizedBox.shrink();
    final style = IsmChatFocusOverlayStyle.of(context);
    final mine = _myReactionNames();

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = (constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : IsmChatDimens.percentWidth(1)) -
            _padding * 2;
        final fitsAll = reactions.length * _cell <= available;
        final quickCount = fitsAll
            ? reactions.length
            : math.max(
                1,
                math.min(
                  _maxQuick,
                  ((available - _cell) / _cell).floor(),
                ),
              );
        final showPlus = !fitsAll && quickCount < reactions.length;
        final columns = quickCount + (showPlus ? 1 : 0);
        final width = columns * _cell + _padding * 2;

        Widget cell(int index) => _ReactionCell(
              emoji: reactions[index],
              selected: mine.contains(reactions[index].name),
              selectedColor: style.reactionSelected,
              // drive() adds no listeners until the cell subscribes, unlike
              // a CurvedAnimation rebuilt on every build.
              animation: widget.animation.drive(
                CurveTween(
                  curve: Interval(
                    math.min(.9, .2 + index * .06),
                    math.min(1.0, .65 + index * .06),
                    curve: Curves.easeOutBack,
                  ),
                ),
              ),
              onTap: () => _onSelected(reactions[index]),
            );

        final content = _expanded
            ? Wrap(
                children: List.generate(reactions.length, cell),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...List.generate(quickCount, cell),
                  if (showPlus)
                    _PlusCell(
                      background: style.reactionSelected,
                      iconColor: style.plusIcon,
                      onTap: () => setState(() => _expanded = true),
                    ),
                ],
              );

        return IsmChatFrostedSurface(
          color: IsmChatFocusOverlayStyle.frosted(
            style.reactionBarBackground,
            isCustom: style.isReactionBarCustom,
          ),
          borderRadius: BorderRadius.circular(_height / 2),
          shadow: style.shadow,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: width,
              child: Padding(
                padding: const EdgeInsets.all(_padding),
                child: content,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReactionCell extends StatefulWidget {
  const _ReactionCell({
    required this.emoji,
    required this.selected,
    required this.selectedColor,
    required this.animation,
    required this.onTap,
  });

  final Emoji emoji;
  final bool selected;
  final Color selectedColor;
  final Animation<double> animation;
  final VoidCallback onTap;

  @override
  State<_ReactionCell> createState() => _ReactionCellState();
}

class _ReactionCellState extends State<_ReactionCell> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: widget.selected,
        label: widget.emoji.name,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapCancel: () => _setPressed(false),
          onTapUp: (_) => _setPressed(false),
          onTap: widget.onTap,
          child: SizedBox.square(
            dimension: _IsmChatFocusReactionBarState._cell,
            child: ScaleTransition(
              scale: widget.animation,
              child: AnimatedScale(
                scale: _pressed ? .8 : 1,
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOut,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.selected
                        ? widget.selectedColor
                        : Colors.transparent,
                  ),
                  child: Center(
                    child: Text(
                      widget.emoji.emoji,
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(fontSize: 29, height: 1.15),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _PlusCell extends StatelessWidget {
  const _PlusCell({
    required this.background,
    required this.iconColor,
    required this.onTap,
  });

  final Color background;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox.square(
            dimension: _IsmChatFocusReactionBarState._cell,
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: background,
                ),
                child: SizedBox.square(
                  dimension: 34,
                  child: Icon(Icons.add_rounded, size: 22, color: iconColor),
                ),
              ),
            ),
          ),
        ),
      );
}
