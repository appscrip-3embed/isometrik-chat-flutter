import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Full-screen viewer for a Plain Text (code block) message: line-number
/// gutter, monospace text that soft-wraps, and a copy action in the app bar.
///
/// Read-only. Text can be selected across lines; line numbers are not part
/// of the selection. Colours come from [IsmChatPlainTextTheme] and the chat
/// page header theme.
class IsmChatPlainTextView extends StatelessWidget {
  const IsmChatPlainTextView({super.key, required this.text});

  /// The block, verbatim (`message.body`).
  final String text;

  /// Pushes the viewer on the SDK navigator.
  static Future<void> open(String text) =>
      IsmChatRoute.goToRoute(IsmChatPlainTextView(text: text));

  /// Lines to show: CRLF normalised, trailing blank lines dropped so the
  /// count matches `plainTextLineCount` on the message.
  static List<String> linesOf(String text) {
    final normalized = text.replaceAll('\r\n', '\n').trimRight();
    if (normalized.isEmpty) return const [];
    return normalized.split('\n');
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: text));
    IsmChatUtility.showToast(IsmChatStrings.plainTextCopied);
  }

  @override
  Widget build(BuildContext context) {
    final theme = IsmChatThemeResolver.plainTextFromConfig(context);
    final headerTheme = IsmChatConfig.chatTheme.chatPageHeaderTheme;
    final lines = linesOf(text);
    final gutterWidth = _gutterWidth(
      context,
      lines.length,
      theme.lineNumberTextStyle,
    );
    return Scaffold(
      backgroundColor: theme.viewerBackgroundColor,
      appBar: IsmChatAppBar(
        elevation: headerTheme?.elevation ?? 0,
        title: Text(
          IsmChatStrings.plainText,
          style: headerTheme?.titleStyle ?? IsmChatStyles.w600White18,
        ),
        action: [
          IconButton(
            tooltip: IsmChatStrings.focusMenuCopy,
            onPressed: _copy,
            icon: Icon(
              Icons.copy_rounded,
              color: headerTheme?.iconColor ?? IsmChatColors.whiteColor,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SelectionArea(
          // Match web `.code-scroll`: monospace lines keep column alignment
          // (ASCII tables); long lines scroll horizontally instead of wrapping.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: IsmChatDimens.edgeInsets16,
            child: SizedBox(
              width: _contentMinWidth(context, lines, theme.codeTextStyle),
              child: ListView.builder(
                shrinkWrap: true,
                physics: const ClampingScrollPhysics(),
                itemCount: lines.length,
                itemBuilder: (_, index) => Padding(
                  padding: EdgeInsets.only(bottom: IsmChatDimens.four),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectionContainer.disabled(
                        child: SizedBox(
                          width: gutterWidth,
                          child: Text(
                            '${index + 1}',
                            textAlign: TextAlign.right,
                            style: theme.lineNumberTextStyle,
                          ),
                        ),
                      ),
                      IsmChatDimens.boxWidth16,
                      Expanded(
                        child: Text(
                          lines[index],
                          style: theme.codeTextStyle,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// At least viewport width so short blocks still use the full screen; wider
  /// when any line is longer (tables pasted from web).
  static double _contentMinWidth(
    BuildContext context,
    List<String> lines,
    TextStyle style,
  ) {
    final viewport = MediaQuery.sizeOf(context).width;
    final scaler = MediaQuery.textScalerOf(context);
    var maxLine = 0.0;
    for (final line in lines) {
      final painter = TextPainter(
        text: TextSpan(text: line, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > maxLine) maxLine = painter.width;
      painter.dispose();
    }
    const gutterPad = 16.0;
    return math.max(viewport, maxLine + gutterPad);
  }

  /// Width of the widest line number, so the text column lines up.
  static double _gutterWidth(
    BuildContext context,
    int lineCount,
    TextStyle style,
  ) {
    final digits = '${lineCount < 1 ? 1 : lineCount}'.length;
    final painter = TextPainter(
      text: TextSpan(text: '9' * digits, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}
