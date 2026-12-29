class LocalMentionAndLinkData {
  LocalMentionAndLinkData({
    required this.text,
    required this.isLink,
    this.isMention = false,
  });

  /// The text as written in the message, so a mention starts with `@`.
  final String text;

  final bool isLink;

  /// A person in the chat, or `@Everyone`. False for a typed `@handle` that
  /// names nobody known.
  final bool isMention;

  /// What to show: a mention reads as the name alone, without its `@`.
  String get displayText =>
      isMention && text.startsWith('@') ? text.substring(1) : text;
}
