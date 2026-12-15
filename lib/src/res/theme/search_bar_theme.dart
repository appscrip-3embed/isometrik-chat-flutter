import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Shared look for the SDK's search fields: the conversation list
/// ([IsmChatSearchConversation]), user / member pickers
/// ([IsmChatUserListSearchBar] on create conversation, broadcast, forward,
/// add participants, public / open lists), global search and the GIF /
/// sticker search.
///
/// Set it once on [IsmChatThemeData.searchBarTheme] to restyle every search
/// field. Each null field keeps that screen's SDK default. A value passed
/// straight to a search widget's constructor still wins over this theme.
///
/// Example, a borderless filled bar:
/// ```dart
/// IsmChatThemeData(
///   searchBarTheme: IsmChatSearchBarTheme(
///     border: OutlineInputBorder(
///       borderRadius: BorderRadius.circular(12),
///       borderSide: BorderSide.none,
///     ),
///     backgroundColor: Color(0xFFF2F3F5),
///   ),
/// )
/// ```
class IsmChatSearchBarTheme {
  const IsmChatSearchBarTheme({
    this.height,
    this.border,
    this.backgroundColor,
    this.hintStyle,
    this.inputStyle,
    this.searchIconSize,
    this.iconColor,
    this.cursorColor,
    this.padding,
  });

  /// Painted height of the field.
  final double? height;

  /// Border for every state (enabled, focused, error, disabled).
  /// Use [InputBorder.none] or an [OutlineInputBorder] with
  /// [BorderSide.none] to hide it.
  final InputBorder? border;

  /// Fill color.
  final Color? backgroundColor;

  /// Placeholder style.
  final TextStyle? hintStyle;

  /// Typed text style.
  final TextStyle? inputStyle;

  /// Search icon size.
  final double? searchIconSize;

  /// Search and clear icon color. Null uses the hint color.
  final Color? iconColor;

  final Color? cursorColor;

  /// Outer padding around the field.
  final EdgeInsetsGeometry? padding;
}
