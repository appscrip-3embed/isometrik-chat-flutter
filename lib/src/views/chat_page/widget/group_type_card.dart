import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Public / Private in group info. Group admins also get Make private or
/// Make public. Shown when the app adds [IsmChatFeature.publicGroups].
class IsmChatGroupTypeCard extends StatefulWidget {
  const IsmChatGroupTypeCard({
    super.key,
    required this.conversation,
    required this.groupTheme,
  });

  final IsmChatConversationModel conversation;
  final IsmChatGroupInfoTheme groupTheme;

  /// Not for a group that is neither private nor public (open).
  static bool isShownFor(IsmChatConversationModel? conversation) =>
      IsmChatProperties.chatPageProperties.features.contains(
        IsmChatFeature.publicGroups,
      ) &&
      conversation?.isGroup == true &&
      (conversation?.conversationId?.isNotEmpty ?? false) &&
      (conversation?.conversationType == IsmChatConversationType.private ||
          conversation?.conversationType == IsmChatConversationType.public);

  @override
  State<IsmChatGroupTypeCard> createState() => _IsmChatGroupTypeCardState();
}

class _IsmChatGroupTypeCardState extends State<IsmChatGroupTypeCard> {
  bool _saving = false;

  bool get _isPublic =>
      widget.conversation.conversationType == IsmChatConversationType.public;

  bool get _canChange =>
      widget.conversation.usersOwnDetails?.isAdmin == true &&
      !widget.conversation.hasCurrentUserLeftGroup;

  String get _changeLabel =>
      _isPublic ? IsmChatStrings.makePrivate : IsmChatStrings.makePublic;

  /// Fades to the new text in place when the type changes.
  Widget _fade(Widget child, AlignmentDirectional alignment) =>
      AnimatedSwitcher(
        duration: _duration,
        layoutBuilder: (current, previous) =>
            Stack(alignment: alignment, children: [...previous, ?current]),
        child: KeyedSubtree(key: ValueKey(_isPublic), child: child),
      );

  Duration get _duration => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 200);

  /// "Group type: Public", with the type's icon before the type.
  Widget _title(TextStyle style) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '${IsmChatStrings.groupType}: '),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Icon(
              _isPublic ? Icons.public_rounded : Icons.lock_outlined,
              size: 16,
              color: style.color,
            ),
          ),
        ),
        TextSpan(
          text: _isPublic
              ? IsmChatStrings.groupTypePublic
              : IsmChatStrings.groupTypePrivate,
        ),
      ],
    ),
    style: style,
  );

  void _explain() => IsmChatContextWidget.showBottomsheetContext<void>(
    context: context,
    showDragHandle: true,
    useRootNavigator: true,
    content: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          IsmChatDesignTokens.gutter,
          0,
          IsmChatDesignTokens.gutter,
          IsmChatDesignTokens.gutter,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _title(widget.groupTheme.sectionTitleTextStyle),
            const SizedBox(height: 8),
            Text(
              _isPublic
                  ? IsmChatStrings.groupTypePublicInfo
                  : IsmChatStrings.groupTypePrivateInfo,
              style: widget.groupTheme.bodyTextStyle,
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _confirm() {
    final next = _isPublic
        ? IsmChatConversationType.private
        : IsmChatConversationType.public;
    return IsmChatConfirmationHelper.present(
      IsmChatConfirmationRequest(
        type: IsmChatConfirmationType.changeGroupType,
        title: _isPublic
            ? IsmChatStrings.makePrivateTitle
            : IsmChatStrings.makePublicTitle,
        body: _isPublic
            ? IsmChatStrings.makePrivateBody
            : IsmChatStrings.makePublicBody,
        conversation: widget.conversation,
        actions: [
          IsmChatConfirmationAction(
            id: IsmChatConfirmationActionId.changeGroupType,
            label: _changeLabel,
            onPressed: () => _change(next),
          ),
        ],
      ),
    );
  }

  Future<void> _change(IsmChatConversationType type) async {
    if (_saving || !mounted) return;
    setState(() => _saving = true);
    try {
      await IsmChatUtility.chatPageController.changeGroupType(
        conversationId: widget.conversation.conversationId ?? '',
        type: type,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.groupTheme;
    final accent = IsmChatDesignTokens.of(context).accent;
    // The whole label opens the explanation, not only its small icon.
    final label = Tooltip(
      message: IsmChatStrings.groupTypeAbout,
      child: InkWell(
        onTap: _explain,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: _fade(
                  _title(theme.sectionTitleTextStyle),
                  AlignmentDirectional.centerStart,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: theme.secondaryTextStyle.color,
              ),
            ],
          ),
        ),
      ),
    );
    final background = accent.withValues(alpha: 0.12);
    // Stays in place while saving, only dimmed, so the row does not jump.
    final button = AnimatedOpacity(
      opacity: _saving ? 0.55 : 1,
      duration: _duration,
      child: FilledButton(
        onPressed: _saving ? null : _confirm,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: accent,
          disabledBackgroundColor: background,
          disabledForegroundColor: accent,
          elevation: 0,
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: const StadiumBorder(),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        child: AnimatedSize(
          duration: _duration,
          child: _fade(Text(_changeLabel), AlignmentDirectional.center),
        ),
      ),
    );
    // Large text leaves no room for the button next to the text.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return IsmChatSectionCard(
      color: theme.surfaceBackgroundColor,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: IsmChatDesignTokens.gutter,
            vertical: 4,
          ),
          child: AnimatedSize(
            // The new text can wrap to another line on a narrow phone.
            duration: _duration,
            alignment: AlignmentDirectional.topStart,
            child: !_canChange
                ? label
                : stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [label, const SizedBox(height: 8), button],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: label,
                        ),
                      ),
                      const SizedBox(width: 8),
                      button,
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
