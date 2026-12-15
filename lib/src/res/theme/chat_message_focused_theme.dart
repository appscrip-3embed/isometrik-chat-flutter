import 'package:flutter/material.dart';

/// Long-press overlay (reaction bar + context menu) on a message.
///
/// Every field is optional; anything left null falls back to the SDK's
/// light / dark design tokens.
class IsmChatFocusedMessageTheme {
  IsmChatFocusedMessageTheme({
    this.fontSize,
    this.decoration,
    this.width,
    this.iconSize,
    this.hight,
    this.menuBackgroundColor,
    this.menuLabelColor,
    this.menuIconColor,
    this.destructiveColor,
    this.dividerColor,
    this.menuBorderRadius,
    this.reactionBarBackgroundColor,
    this.reactionSelectedColor,
    this.barrierColor,
    this.barrierBlur,
  });

  /// Menu label font size.
  final double? fontSize;

  /// Menu icon size.
  final double? iconSize;

  /// Menu width.
  final double? width;

  /// Menu row height.
  final double? hight;

  /// Web menu decoration.
  final BoxDecoration? decoration;

  /// Context menu card background (mobile).
  final Color? menuBackgroundColor;

  /// Context menu label color (mobile).
  final Color? menuLabelColor;

  /// Context menu icon color (mobile).
  final Color? menuIconColor;

  /// Label / icon color of destructive items such as Delete (mobile).
  final Color? destructiveColor;

  /// Divider between menu groups (mobile).
  final Color? dividerColor;

  /// Context menu corner radius (mobile).
  final BorderRadius? menuBorderRadius;

  /// Reaction bar background (mobile).
  final Color? reactionBarBackgroundColor;

  /// Highlight behind the reaction the current user already gave, and the
  /// "+" button fill (mobile).
  final Color? reactionSelectedColor;

  /// Dim color over the chat behind the overlay (mobile). Null → the popup
  /// barrier (`IsmChatDialogTheme.barrierColor`).
  final Color? barrierColor;

  /// Blur sigma of the chat behind the overlay (mobile). Null or 0 → no
  /// blur, matching SDK popups.
  final double? barrierBlur;
}
