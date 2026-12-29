import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Rich text for chat bodies with @mentions, URLs, phones, and emails.
///
/// Uses [TextSpan] for mentions (not [WidgetSpan]) so multiple mentions wrap
/// cleanly on mobile. Reuse in message bubbles, reply snippets, and composer.
class IsmChatMentionRichText extends StatelessWidget {
  const IsmChatMentionRichText({
    required this.body,
    required this.style,
    super.key,
    this.message,
    this.mentionedUsers,
    this.maxLines,
    this.overflow,
    this.enableMentionTap = true,
    this.textAlign,
    this.trailingSpan,
    this.searchHighlight = false,
    this.highlightQuery,
    this.highlightColor,
  });

  final String body;
  final TextStyle style;

  /// When set, drives [MentionMessage.resolveMentionedUser] and mention taps.
  final IsmChatMessageModel? message;

  /// Used when [message] is null (e.g. reply parent text only).
  final List<UserDetails>? mentionedUsers;

  final int? maxLines;
  final TextOverflow? overflow;
  final bool enableMentionTap;
  final TextAlign? textAlign;

  /// Appended after [body], e.g. invisible room for a chat bubble's time row.
  final InlineSpan? trailingSpan;

  /// Follow the chat page's in-chat search: highlights
  /// [IsmChatPageController.messageSearchQuery] while search is open (and
  /// [message] belongs to the open chat). Chat bubbles set this.
  final bool searchHighlight;

  /// Fixed query to highlight (case-insensitive). Wins over [searchHighlight].
  final String? highlightQuery;

  /// Background for [highlightQuery] matches. Null → SDK search highlight.
  final Color? highlightColor;

  List<LocalMentionAndLinkData> get _segments {
    if (message != null) {
      return message!.mentionListForBody(body);
    }
    return MentionMessage.mentionSegmentsForReplyBody(
      body,
      mentionedUsers: mentionedUsers,
    );
  }

  @override
  Widget build(BuildContext context) {
    final fixedQuery = highlightQuery?.trim() ?? '';
    if (fixedQuery.isNotEmpty || !searchHighlight) {
      return _buildRichText(
        context,
        fixedQuery,
        highlightColor ?? searchHighlightColor(context, active: false),
      );
    }
    if (!IsmChatUtility.chatPageControllerRegistered) {
      return _buildRichText(context, '', null);
    }
    final controller = IsmChatUtility.chatPageController;
    return Obx(() {
      final query = controller.isInMessageSearch
          ? controller.messageSearchQuery
          : '';
      if (query.isEmpty ||
          (message?.conversationId ?? '') !=
              (controller.conversation?.conversationId ?? '')) {
        return _buildRichText(context, '', null);
      }
      final active = (message?.messageId ?? '').isNotEmpty &&
          controller.activeMatchMessageId == message?.messageId;
      return _buildRichText(
        context,
        query,
        highlightColor ?? searchHighlightColor(context, active: active),
      );
    });
  }

  /// SDK search highlight: [IsmChatPageTheme.searchHighlightColor] /
  /// [IsmChatPageTheme.searchActiveHighlightColor], else amber for the mode.
  static Color searchHighlightColor(
    BuildContext context, {
    required bool active,
  }) {
    final theme = IsmChatConfig.chatTheme.chatPageTheme;
    final custom = active
        ? theme?.searchActiveHighlightColor
        : theme?.searchHighlightColor;
    if (custom != null) return custom;
    final isDark =
        IsmChatThemeResolver.brightness(context) == Brightness.dark;
    if (isDark) {
      return active
          ? const Color(0xFFB7862B)
          : const Color(0xFFB7862B).withValues(alpha: .45);
    }
    return active
        ? const Color(0xFFFFC94D)
        : const Color(0xFFFFE08A).withValues(alpha: .8);
  }

  Widget _buildRichText(
    BuildContext context,
    String query,
    Color? color,
  ) {
    // [RichText] (unlike [Text]) ignores [DefaultTextStyle]. Styles without a
    // color (e.g. the light thread theme's bodyStyle) would otherwise paint
    // plain segments white while only mentions get an explicit color.
    final resolvedStyle = DefaultTextStyle.of(context).style.merge(style);
    return RichText(
      textAlign: textAlign ?? TextAlign.start,
      text: TextSpan(
        style: resolvedStyle,
        children: [
          ..._segments.expand(
            (e) => highlightSpans(
              _spanForSegment(e, resolvedStyle),
              query: query,
              color: color,
            ),
          ),
          if (trailingSpan != null) trailingSpan!,
        ],
      ),
      softWrap: true,
      maxLines: maxLines,
      overflow: overflow ?? TextOverflow.clip,
    );
  }

  /// Splits [span]'s text around case-insensitive [query] hits; hits get
  /// [color] as background. Style, size and tap recognizer are kept, so
  /// layout is identical to the unsplit span. Returns `[span]` when there is
  /// nothing to highlight.
  static List<InlineSpan> highlightSpans(
    TextSpan span, {
    required String query,
    required Color? color,
  }) {
    final text = span.text ?? '';
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty || color == null || text.isEmpty) return [span];
    final haystack = text.toLowerCase();
    // toLowerCase can change length for a few scripts; offsets would drift.
    if (haystack.length != text.length) return [span];
    var hit = haystack.indexOf(needle);
    if (hit < 0) return [span];

    final base = span.style;
    final highlighted = (base ?? const TextStyle()).copyWith(
      backgroundColor: color,
    );
    final pieces = <InlineSpan>[];
    var start = 0;
    while (hit >= 0) {
      if (hit > start) {
        pieces.add(TextSpan(
          text: text.substring(start, hit),
          style: base,
          recognizer: span.recognizer,
        ));
      }
      final end = hit + needle.length;
      pieces.add(TextSpan(
        text: text.substring(hit, end),
        style: highlighted,
        recognizer: span.recognizer,
      ));
      start = end;
      hit = haystack.indexOf(needle, start);
    }
    if (start < text.length) {
      pieces.add(TextSpan(
        text: text.substring(start),
        style: base,
        recognizer: span.recognizer,
      ));
    }
    return pieces;
  }

  TextSpan _spanForSegment(LocalMentionAndLinkData e, TextStyle style) {
    if (!e.isLink) {
      return TextSpan(text: e.text, style: style);
    }

    final mentionStyle = ismChatMentionTextStyle(style);

    if (e.text.startsWith('@')) {
      return TextSpan(
        text: e.displayText,
        style: mentionStyle,
        recognizer: enableMentionTap
            ? (TapGestureRecognizer()
              ..onTap = () async {
                if (!IsmChatUtility.chatPageControllerRegistered) return;
                if (message == null) return;
                final mentioned =
                    message!.resolveMentionedUser(e.text.substring(1));
                if (mentioned == null) return;
                await IsmChatUtility.chatPageController
                    .onMentionLinkTapped(message!, e.text);
              })
            : null,
      );
    }

    return TextSpan(
      text: e.text,
      style: mentionStyle,
      recognizer: TapGestureRecognizer()
        ..onTap = () async {
          if (e.text.contains(RegExp(r'^\d{9,13}$'))) {
            await IsmChatContextWidget.showDialogContext(
              content: IsmChatAlertDialogBox(
                title: IsmChatStrings.thisPhoneNumberNotonChat,
                tone: IsmChatDialogTone.info,
                icon: Icons.phone_outlined,
                actionLabels: [
                  '${IsmChatStrings.dial} ${e.text}',
                  IsmChatStrings.addToContact,
                ],
                callbackActions: [
                  () {
                    IsmChatUtility.dialNumber(e.text);
                  },
                  () async {
                    await IsmChatUtility.openContactSaveScreen(
                      Contact(
                        phones: [Phone(number: e.text)],
                      ),
                    );
                  },
                ],
              ),
            );
          } else if (e.text.contains('@') && !e.text.startsWith('@')) {
            final emailUri = Uri(scheme: 'mailto', path: e.text);
            if (await canLaunchUrl(emailUri)) {
              await launchUrl(emailUri);
            }
          } else if (e.text.startsWith('http') || e.text.startsWith('www')) {
            final url = e.text.startsWith('www')
                ? 'https://${e.text}'
                : e.text;
            if (await canLaunchUrl(Uri.parse(url))) {
              await launchUrl(Uri.parse(url));
            }
          }
        },
    );
  }

  /// Plain [TextSpan] list for [TextPainter] overflow checks (no gesture recognizers).
  static List<InlineSpan> measurementSpans(
    String body,
    TextStyle style,
    List<LocalMentionAndLinkData> segments,
  ) =>
      segments
          .map(
            (e) => TextSpan(
              text: e.displayText,
              style: e.isLink ? ismChatMentionTextStyle(style) : style,
            ),
          )
          .toList();
}