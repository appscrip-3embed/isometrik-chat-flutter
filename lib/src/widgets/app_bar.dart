import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

@protected
class IsmChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  const IsmChatAppBar({
    required this.title,
    this.onBack,
    this.height,
    this.action,
    this.backIcon,
    this.leading,
    this.leadingWidth,
    this.shadowColor,
    this.backgroundColor,
    this.centerTitle,
    this.elevation,
    this.shape,
    this.surfaceTintColor,
    this.titleSpacing,
    this.bottom,
    super.key,
  });

  final double? height;
  final Widget title;
  final IconData? backIcon;

  final VoidCallback? onBack;

  final Color? shadowColor;

  final Color? surfaceTintColor;

  final Color? backgroundColor;

  final Widget? leading;

  final bool? centerTitle;

  final List<Widget>? action;

  final ShapeBorder? shape;
  final double? titleSpacing;

  final double? elevation;

  final double? leadingWidth;

  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize =>
      Size.fromHeight(height ?? IsmChatDimens.appBarHeight);

  @override
  Widget build(BuildContext context) => AppBar(
        // Fill the reserved [preferredSize]; the default 56px toolbar would sit
        // at the top and leave an empty band under the title. With a [bottom]
        // the toolbar keeps its default height (it shares the bar with it).
        toolbarHeight: bottom == null ? preferredSize.height : null,
        bottom: bottom,
        titleSpacing: titleSpacing,
        centerTitle: centerTitle ?? true,
        shape: shape,
        elevation: elevation,
        surfaceTintColor: surfaceTintColor,
        shadowColor: shadowColor,
        leadingWidth: leadingWidth,
        backgroundColor: backgroundColor ??
            IsmChatConfig.chatTheme.chatPageHeaderTheme?.backgroundColor ??
            IsmChatConfig.chatTheme.primaryColor,
        leading: leading ??
            IconButton(
              onPressed: onBack ?? IsmChatRoute.goBack,
              icon: Icon(
                IsmChatResponsive.isWeb(context)
                    ? Icons.close_rounded
                    : backIcon ?? Icons.arrow_back_rounded,
                color: IsmChatConfig.chatTheme.chatPageHeaderTheme?.iconColor ??
                    IsmChatColors.whiteColor,
              ),
            ),
        title: title,
        actions: action,
      );
}
