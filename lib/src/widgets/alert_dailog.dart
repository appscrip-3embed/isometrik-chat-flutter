import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/focus_reaction_bar.dart';

/// SDK popup: centred title + body, full-width stacked actions.
///
/// - Background matches the long-press message menu
///   ([IsmChatFocusOverlayStyle.menuBackground]) unless the host sets
///   [IsmChatThemeData.dialogTheme].
/// - No icon by default; set [IsmChatDialogTheme.showIcon] to `true` for a
///   tone icon badge above the title.
/// - The first action is filled, further actions are tonal, cancel is a quiet
///   text button.
/// - With no actions it is a notice: one filled button labelled [cancelLabel].
/// - Every tone uses the host primary colour ([IsmChatThemeData.primaryColor]
///   via [IsmChatDesignTokens.accent]) by default. [tone] picks the icon and
///   haptics; a host opts into red / amber with
///   [IsmChatDialogTheme.destructiveColor] / [IsmChatDialogTheme.warningColor].
class IsmChatAlertDialogBox extends StatelessWidget {
  const IsmChatAlertDialogBox({
    super.key,
    this.title = 'Are you sure?',
    this.actionLabels,
    this.callbackActions,
    this.cancelLabel,
    this.onCancel,
    this.content,
    this.body,
    this.tone = IsmChatDialogTone.neutral,
    this.icon,
    this.contentPadding,
    this.shape,
    this.contentTextStyle,
  }) : assert(
          (actionLabels == null && callbackActions == null) ||
              (actionLabels != null &&
                  callbackActions != null &&
                  actionLabels.length == callbackActions.length),
          'Equal number of actionLabels & callbackActions must be passed',
        );

  /// Dialog body copy styled with [IsmChatDialogTheme.contentTextStyle].
  ///
  /// Use when building confirmation dialog content from a [body] string.
  static Widget themedBodyText(BuildContext context, String text) {
    final dialogTheme = IsmChatThemeResolver.dialogFromConfig(context);
    return Text(
      text,
      style: dialogTheme.contentTextStyle,
      textAlign: TextAlign.center,
    );
  }

  final String title;
  final List<String>? actionLabels;
  final List<VoidCallback>? callbackActions;

  /// Defaults to [IsmChatStrings.cancel] when null (resolved at build time for l10n).
  final String? cancelLabel;
  final VoidCallback? onCancel;

  /// Custom body (e.g. a text field). Takes precedence over [body].
  final Widget? content;

  /// Plain-text body shown under [title].
  final String? body;

  /// Visual intent — tints the icon badge and action buttons.
  final IsmChatDialogTone tone;

  /// Badge icon, shown only when [IsmChatDialogTheme.showIcon] is `true`.
  /// Null → default icon for [tone] ([IsmChatDialogTone.neutral] has none).
  final IconData? icon;
  final TextStyle? contentTextStyle;
  final ShapeBorder? shape;
  final EdgeInsetsGeometry? contentPadding;

  static const double _maxWidth = 340;
  static const double _badgeSize = 52;
  static const double _buttonHeight = 48;

  static IconData? defaultIconFor(IsmChatDialogTone tone) => switch (tone) {
        IsmChatDialogTone.destructive => Icons.delete_outline_rounded,
        IsmChatDialogTone.warning => Icons.error_outline_rounded,
        IsmChatDialogTone.info => Icons.info_outline_rounded,
        IsmChatDialogTone.neutral => null,
      };

  /// Tone colour: host override for that tone, else the primary colour.
  Color _toneColor(IsmChatDialogTheme theme, Color accent) => switch (tone) {
        IsmChatDialogTone.destructive => theme.destructiveColor ?? accent,
        IsmChatDialogTone.warning => theme.warningColor ?? accent,
        IsmChatDialogTone.info || IsmChatDialogTone.neutral => accent,
      };

  Widget? _resolveBody() {
    if (content != null) return content;
    if (body == null || body!.isEmpty) return null;
    return Text(body!, textAlign: TextAlign.center);
  }

  void _dismiss() => onCancel != null ? onCancel!() : IsmChatRoute.goBack();

  @override
  Widget build(BuildContext context) {
    final dialogTheme = IsmChatThemeResolver.dialogFromConfig(context);
    final tokens = IsmChatDesignTokens.of(context);
    final accent = dialogTheme.accentColor ?? tokens.accent;
    final toneColor = _toneColor(dialogTheme, accent);
    // Notices (warning, no actions) keep the primary-coloured OK button.
    final actionColor =
        tone == IsmChatDialogTone.destructive ? toneColor : accent;
    final soft = toneColor.withValues(alpha: tokens.isDark ? .22 : .12);
    final badgeIcon = icon ?? defaultIconFor(tone);
    final showBadge = (dialogTheme.showIcon ?? false) && badgeIcon != null;
    // Host dialog theme wins; otherwise match the long-press menu surface.
    final hostDialogTheme = IsmChatConfig.chatTheme.dialogTheme;
    final menuStyle =
        hostDialogTheme == null ? IsmChatFocusOverlayStyle.of(context) : null;
    final background = menuStyle?.menuBackground ?? dialogTheme.backgroundColor;
    final titleStyle = menuStyle == null
        ? dialogTheme.titleTextStyle
        : dialogTheme.titleTextStyle.copyWith(color: menuStyle.label);
    final resolvedCancelLabel = cancelLabel ?? IsmChatStrings.cancel;
    final buttonRadius =
        dialogTheme.buttonRadius ?? IsmChatDialogTheme.defaultButtonRadius;
    final bodyWidget = _resolveBody();
    final labels = actionLabels ?? const <String>[];
    final callbacks = callbackActions ?? const <VoidCallback>[];
    final isDestructive = tone == IsmChatDialogTone.destructive;

    final buttons = <Widget>[];
    if (labels.isEmpty) {
      buttons.add(
        _DialogButton(
          label: resolvedCancelLabel,
          background: accent,
          foreground: IsmChatDesignTokens.foregroundFor(accent),
          radius: buttonRadius,
          tokens: tokens,
          onTap: () {
            HapticFeedback.lightImpact();
            _dismiss();
          },
        ),
      );
    } else {
      for (var i = 0; i < labels.length; i++) {
        final filled = i == 0;
        final action = callbacks[i];
        buttons.add(
          _DialogButton(
            label: labels[i],
            background: filled
                ? actionColor
                : actionColor.withValues(alpha: tokens.isDark ? .22 : .12),
            foreground: filled
                ? IsmChatDesignTokens.foregroundFor(actionColor)
                : actionColor,
            radius: buttonRadius,
            tokens: tokens,
            onTap: () {
              isDestructive
                  ? HapticFeedback.mediumImpact()
                  : HapticFeedback.lightImpact();
              IsmChatRoute.goBack();
              action.call();
            },
          ),
        );
      }
      buttons.add(
        _DialogButton(
          label: resolvedCancelLabel,
          background: Colors.transparent,
          foreground: tokens.textSecondary,
          textStyle: dialogTheme.cancelTextStyle,
          radius: buttonRadius,
          tokens: tokens,
          onTap: () {
            HapticFeedback.selectionClick();
            _dismiss();
          },
        ),
      );
    }

    final resolvedShape = shape ??
        dialogTheme.shape ??
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(IsmChatDialogTheme.defaultRadius),
        );

    return StatusBarTransparent(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) => Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.scale(scale: .94 + (.06 * value), child: child),
        ),
        child: Dialog(
          backgroundColor: background,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          insetPadding: switch (dialogTheme.insetPadding) {
            final EdgeInsets inset => inset,
            _ => const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          },
          shape: resolvedShape,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showBadge) ...[
                    Center(
                      child: Container(
                        width: _badgeSize,
                        height: _badgeSize,
                        decoration: BoxDecoration(
                          color: soft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(badgeIcon, color: toneColor, size: 26),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: titleStyle.copyWith(height: 1.3),
                    ),
                  ),
                  if (bodyWidget != null) ...[
                    const SizedBox(height: 8),
                    Padding(
                      padding: contentPadding ??
                          const EdgeInsets.symmetric(horizontal: 4),
                      child: DefaultTextStyle.merge(
                        textAlign: TextAlign.center,
                        style:
                            (contentTextStyle ?? dialogTheme.contentTextStyle)
                                .copyWith(height: 1.4),
                        child: bodyWidget,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  for (var i = 0; i < buttons.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    buttons[i],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogButton extends StatelessWidget {
  const _DialogButton({
    required this.label,
    required this.background,
    required this.foreground,
    required this.radius,
    required this.tokens,
    required this.onTap,
    this.textStyle,
  });

  final String label;
  final Color background;
  final Color foreground;
  final double radius;
  final IsmChatDesignTokens tokens;
  final VoidCallback onTap;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    return Material(
      color: background,
      borderRadius: borderRadius,
      child: InkWell(
        borderRadius: borderRadius,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: IsmChatAlertDialogBox._buttonHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Center(
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textStyle ?? tokens.button.copyWith(color: foreground),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
