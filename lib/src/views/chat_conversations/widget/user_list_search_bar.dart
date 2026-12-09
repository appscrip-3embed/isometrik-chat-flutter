import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Permanent search field for member / conversation picker screens.
///
/// Styling matches [IsmChatSearchConversation] (themed body field, not header
/// [IsmChatInputField]). Use this above user lists on create conversation,
/// broadcast, forward, public/open lists, etc. For the main chat conversation
/// list, use [IsmChatSearchConversation] instead.
///
/// Each null constructor value falls back to
/// [IsmChatThemeData.searchBarTheme], then to the SDK default.
///
/// Pair scrollable lists with [dismissKeyboardOnPickerScroll] in a
/// [NotificationListener] so the keyboard hides when the user scrolls.
class IsmChatUserListSearchBar extends StatelessWidget {
  const IsmChatUserListSearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
    this.onClear,
    this.hintText,
    this.height,
    this.border,
    this.backgroundColor,
    this.hintStyle,
    this.inputStyle,
    this.searchIconSize,
    this.cursorColor,
    this.padding,
    this.focusNode,
    this.onSubmitted,
    this.keepKeyboardOpen = false,
    this.clearIcon,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  /// Called after the field is cleared (suffix close). Use to restore lists.
  final VoidCallback? onClear;

  /// Placeholder. Null uses [IsmChatStrings.searchUser].
  final String? hintText;

  final double? height;
  final InputBorder? border;
  final Color? backgroundColor;
  final TextStyle? hintStyle;
  final TextStyle? inputStyle;
  final double? searchIconSize;
  final Color? cursorColor;

  /// Outer padding around the field. Null uses [IsmChatDimens.edgeInsets10_4].
  final EdgeInsetsGeometry? padding;

  /// Focus node of the field, e.g. to open the keyboard programmatically.
  final FocusNode? focusNode;

  /// Keyboard search key. Null hides the keyboard.
  final ValueChanged<String>? onSubmitted;

  /// Keeps the keyboard up on a tap outside the field and on clear, e.g.
  /// when controls next to the field (match arrows) are used while typing.
  final bool keepKeyboardOpen;

  /// Icon of the clear button shown while the field has text. Null uses
  /// [Icons.close_outlined].
  final IconData? clearIcon;

  void _handleClear() {
    controller.clear();
    onChanged('');
    onClear?.call();
    if (!keepKeyboardOpen) IsmChatUtility.hideKeyboard();
  }

  @override
  Widget build(BuildContext context) {
    final textFieldTheme = IsmChatThemeResolver.textFieldFromConfig(context);
    final searchTheme = IsmChatConfig.chatTheme.searchBarTheme;
    final resolvedInputStyle = inputStyle ??
        searchTheme?.inputStyle ??
        (textFieldTheme.inputTextStyle ?? IsmChatStyles.w400Black18)
            .copyWith(fontSize: IsmChatDimens.forteen);
    final resolvedHintStyle = hintStyle ??
        searchTheme?.hintStyle ??
        (textFieldTheme.hintTextStyle ?? resolvedInputStyle)
            .copyWith(fontSize: IsmChatDimens.forteen);
    final borderColor = textFieldTheme.borderColor ??
        IsmChatConfig.chatTheme.borderColor ??
        IsmChatColors.greyColor.applyIsmOpacity(.5);
    final iconColor = searchTheme?.iconColor ??
        resolvedHintStyle.color ??
        resolvedInputStyle.color;
    final resolvedHeight = height ?? searchTheme?.height ?? 52;
    final resolvedSearchIconSize =
        searchIconSize ?? searchTheme?.searchIconSize ?? IsmChatDimens.twenty;
    final iconSlot = resolvedSearchIconSize * 2 > resolvedHeight
        ? resolvedHeight
        : resolvedSearchIconSize * 2;
    final resolvedBorder = border ??
        searchTheme?.border ??
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(IsmChatDimens.fifteen),
          borderSide: BorderSide(color: borderColor),
        );

    return Padding(
      padding: padding ?? searchTheme?.padding ?? IsmChatDimens.edgeInsets10_4,
      child: SizedBox(
        height: resolvedHeight,
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => TextField(
            controller: controller,
            focusNode: focusNode,
            autofocus: false,
            enableSuggestions: false,
            autocorrect: false,
            expands: true,
            maxLines: null,
            textAlignVertical: TextAlignVertical.center,
            textInputAction: TextInputAction.search,
            cursorColor: cursorColor ??
                searchTheme?.cursorColor ??
                textFieldTheme.cursorColor,
            style: resolvedInputStyle,
            onTapOutside:
                keepKeyboardOpen ? (_) {} : (_) => IsmChatUtility.hideKeyboard(),
            onSubmitted: onSubmitted ?? (_) => IsmChatUtility.hideKeyboard(),
            onChanged: onChanged,
            decoration: InputDecoration(
              hintText: hintText ?? IsmChatStrings.searchUser,
              hintStyle: resolvedHintStyle,
              isDense: true,
              filled: true,
              fillColor: backgroundColor ??
                  searchTheme?.backgroundColor ??
                  textFieldTheme.backgroundColor,
              contentPadding: IsmChatDimens.edgeInsets10_0,
              prefixIcon: Icon(
                Icons.search_rounded,
                color: iconColor,
                size: resolvedSearchIconSize,
              ),
              prefixIconConstraints: BoxConstraints(
                minWidth: iconSlot,
                minHeight: iconSlot,
                maxHeight: resolvedHeight,
              ),
              suffixIconConstraints: BoxConstraints(
                minWidth: iconSlot,
                minHeight: iconSlot,
                maxHeight: resolvedHeight,
              ),
              suffixIcon: value.text.isNotEmpty
                  ? IconButton(
                      padding: EdgeInsets.zero,
                      constraints: BoxConstraints(
                        minWidth: iconSlot,
                        minHeight: iconSlot,
                        maxHeight: resolvedHeight,
                      ),
                      highlightColor: IsmChatColors.transparent,
                      disabledColor: IsmChatColors.transparent,
                      hoverColor: IsmChatColors.transparent,
                      splashColor: IsmChatColors.transparent,
                      focusColor: IsmChatColors.transparent,
                      onPressed: _handleClear,
                      icon: Icon(
                        clearIcon ?? Icons.close_outlined,
                        color:
                            searchTheme?.iconColor ?? resolvedInputStyle.color,
                        size: IsmChatDimens.twenty,
                      ),
                    )
                  : null,
              border: resolvedBorder,
              enabledBorder: resolvedBorder,
              focusedBorder: resolvedBorder,
              errorBorder: resolvedBorder,
              focusedErrorBorder: resolvedBorder,
              disabledBorder: resolvedBorder,
            ),
          ),
        ),
      ),
    );
  }
}

/// Hides the keyboard when the user starts scrolling a picker list.
///
/// Return `false` so other [ScrollNotification] listeners can still run
/// when nested; return `true` if this is the only listener and you want to
/// absorb the notification.
bool dismissKeyboardOnPickerScroll(
  ScrollNotification notification, {
  bool absorb = false,
}) {
  if (notification is ScrollStartNotification ||
      notification is UserScrollNotification) {
    IsmChatUtility.hideKeyboard();
  }
  return absorb;
}
