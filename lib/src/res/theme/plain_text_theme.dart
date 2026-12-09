import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Theme for Plain Text (code block) messages: the `<>` tile in the bubble
/// ([IsmChatPlainTextMessage]) and the full viewer ([IsmChatPlainTextView]).
///
/// Omit in app config for SDK light/dark defaults ([IsmChatThemeResolver]).
/// Pass a full instance, or tweak a default with
/// `IsmChatPlainTextTheme.light().copyWith(...)`.
///
/// The bubble's title / subtitle / inset colours come from the message theme
/// (same as document bubbles), so they follow [IsmChatPageTheme.selfMessageTheme]
/// and [IsmChatPageTheme.opponentMessageTheme].
class IsmChatPlainTextTheme {
  const IsmChatPlainTextTheme({
    required this.iconBackgroundColor,
    required this.iconColor,
    required this.viewerBackgroundColor,
    required this.codeTextStyle,
    required this.lineNumberTextStyle,
  });

  factory IsmChatPlainTextTheme.light() => IsmChatPlainTextTheme.fromTokens(
        IsmChatDesignTokens.forBrightness(Brightness.light),
      );

  factory IsmChatPlainTextTheme.dark() => IsmChatPlainTextTheme.fromTokens(
        IsmChatDesignTokens.forBrightness(Brightness.dark),
      );

  /// SDK default built from [IsmChatDesignTokens].
  factory IsmChatPlainTextTheme.fromTokens(IsmChatDesignTokens tokens) =>
      IsmChatPlainTextTheme(
        iconBackgroundColor: tokens.accent,
        iconColor: tokens.onAccent,
        viewerBackgroundColor: tokens.canvas,
        codeTextStyle: tokens.subhead.copyWith(
          color: tokens.textPrimary,
          fontFamily: monospaceFontFamily,
          fontFamilyFallback: monospaceFontFallback,
          height: 1.45,
        ),
        lineNumberTextStyle: tokens.subhead.copyWith(
          color: tokens.textTertiary,
          fontFamily: monospaceFontFamily,
          fontFamilyFallback: monospaceFontFallback,
          height: 1.45,
        ),
      );

  /// Generic monospace family (Android, web). Apple platforms resolve
  /// [monospaceFontFallback].
  static const String monospaceFontFamily = 'monospace';

  static const List<String> monospaceFontFallback = [
    'Menlo',
    'SF Mono',
    'Courier New',
    'Courier',
  ];

  /// Fill of the `<>` tile in the bubble.
  final Color iconBackgroundColor;

  /// `<>` glyph colour.
  final Color iconColor;

  /// Viewer page background.
  final Color viewerBackgroundColor;

  /// Text in the viewer. Keep a monospace family so columns line up.
  final TextStyle codeTextStyle;

  /// Line-number gutter in the viewer.
  final TextStyle lineNumberTextStyle;

  IsmChatPlainTextTheme copyWith({
    Color? iconBackgroundColor,
    Color? iconColor,
    Color? viewerBackgroundColor,
    TextStyle? codeTextStyle,
    TextStyle? lineNumberTextStyle,
  }) =>
      IsmChatPlainTextTheme(
        iconBackgroundColor: iconBackgroundColor ?? this.iconBackgroundColor,
        iconColor: iconColor ?? this.iconColor,
        viewerBackgroundColor:
            viewerBackgroundColor ?? this.viewerBackgroundColor,
        codeTextStyle: codeTextStyle ?? this.codeTextStyle,
        lineNumberTextStyle: lineNumberTextStyle ?? this.lineNumberTextStyle,
      );
}
