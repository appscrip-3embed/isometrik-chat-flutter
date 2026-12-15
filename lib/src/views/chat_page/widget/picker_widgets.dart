import 'package:azlistview/azlistview.dart';
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Shared look for the in-chat list pickers: add participants
/// ([IsmChatGroupEligibleUser]), contacts to send ([IsmChatContactView]) and
/// forward ([IsmChatForwardView]).
///
/// Colours come from [IsmChatThemeResolver.groupInfoFromConfig] (so a host
/// `groupInfoTheme` applies) and [IsmChatDesignTokens] for accents.
class IsmChatPickerStyle {
  IsmChatPickerStyle._(this.theme, this.tokens);

  factory IsmChatPickerStyle.of(BuildContext context) => IsmChatPickerStyle._(
        IsmChatThemeResolver.groupInfoFromConfig(context),
        IsmChatDesignTokens.of(context),
      );

  final IsmChatGroupInfoTheme theme;
  final IsmChatDesignTokens tokens;

  Color get background => theme.surfaceBackgroundColor;
  Color get accent => tokens.accent;

  /// Selected row tint.
  Color get selectedTint => tokens.accent.withValues(alpha: .08);

  /// Text style for the empty / no-results message.
  TextStyle get emptyStyle => theme.listTileTitleTextStyle;

  /// Search field styled for the picker background (chat-list defaults of
  /// [IsmChatUserListSearchBar] stay as they are). A host
  /// [IsmChatThemeData.searchBarTheme] overrides each piece it sets.
  Widget searchBar({
    required TextEditingController controller,
    required ValueChanged<String> onChanged,
    VoidCallback? onClear,
    String? hintText,
  }) {
    final searchTheme = IsmChatConfig.chatTheme.searchBarTheme;
    return IsmChatUserListSearchBar(
      controller: controller,
      hintText: hintText,
      height: searchTheme?.height ?? 44,
      padding: searchTheme?.padding ??
          const EdgeInsets.fromLTRB(
            IsmChatDesignTokens.gutter,
            10,
            IsmChatDesignTokens.gutter,
            10,
          ),
      backgroundColor: searchTheme?.backgroundColor ?? theme.searchFillColor,
      inputStyle: searchTheme?.inputStyle ?? theme.inputTextStyle,
      hintStyle: searchTheme?.hintStyle ?? theme.searchHintTextStyle,
      cursorColor: searchTheme?.cursorColor ?? tokens.accent,
      border: searchTheme?.border ??
          OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
      onChanged: onChanged,
      onClear: onClear,
    );
  }

  /// Big letter bubble shown while dragging the A–Z bar.
  Widget indexHint(BuildContext context, String hint) => Container(
        alignment: Alignment.center,
        width: 72,
        height: 72,
        decoration: BoxDecoration(color: tokens.accent, shape: BoxShape.circle),
        child: Text(
          hint,
          style: tokens.headline.copyWith(color: tokens.onAccent, fontSize: 28),
        ),
      );

  /// A–Z bar options for [AzListView].
  IndexBarOptions get indexBarOptions => IndexBarOptions(
        needRebuild: true,
        textStyle: tokens.micro.copyWith(color: tokens.textSecondary),
        selectTextStyle: tokens.micro.copyWith(
          color: tokens.onAccent,
          fontWeight: FontWeight.w700,
        ),
        selectItemDecoration: BoxDecoration(
          color: tokens.accent,
          shape: BoxShape.circle,
        ),
        indexHintDecoration: const BoxDecoration(color: Colors.transparent),
        indexHintChildAlignment: Alignment.center,
        indexHintHeight: IsmChatDimens.percentHeight(.2),
      );
}

/// Letter header between picker sections ("A", "B"…). `#` shows the
/// "Invite to <app>" line like [IsmChatUtility.buildSusWidget].
class IsmChatPickerIndexHeader extends StatelessWidget {
  const IsmChatPickerIndexHeader({super.key, required this.tag});

  final String tag;

  @override
  Widget build(BuildContext context) {
    final style = IsmChatPickerStyle.of(context);
    final label = tag == '#'
        ? '${IsmChatStrings.inviteToChat} ${IsmChatConfig.communicationConfig.projectConfig.appName}'
        : tag;
    return Container(
      width: double.infinity,
      color: style.background,
      padding: const EdgeInsets.fromLTRB(
        IsmChatDesignTokens.gutter,
        14,
        IsmChatDesignTokens.gutter,
        6,
      ),
      child: Text(
        tag == '#' ? label : label.toUpperCase(),
        style: style.theme.captionTextStyle.copyWith(color: style.accent),
      ),
    );
  }
}

/// Selectable picker row: avatar, title / subtitle and a round check.
class IsmChatPickerRow extends StatelessWidget {
  const IsmChatPickerRow({
    super.key,
    required this.avatar,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final Widget avatar;

  /// Usually a [Text]; a [RichText] for search-match highlighting.
  final Widget title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = IsmChatPickerStyle.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? style.selectedTint : style.background,
        child: InkWell(
          onTap: onTap,
          mouseCursor: SystemMouseCursors.click,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: IsmChatDesignTokens.gutter,
                vertical: 8,
              ),
              child: Row(
                children: [
                  SizedBox.square(dimension: 44, child: avatar),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DefaultTextStyle.merge(
                          style: style.theme.listTileTitleTextStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          child: title,
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: style.theme.listTileSubtitleTextStyle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  IsmChatSelectionCheck(selected: selected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round selection indicator (accent fill + tick when selected).
class IsmChatSelectionCheck extends StatelessWidget {
  const IsmChatSelectionCheck({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final tokens = IsmChatDesignTokens.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? tokens.accent : Colors.transparent,
        border: Border.all(
          color: selected ? tokens.accent : tokens.textTertiary,
          width: 1.5,
        ),
      ),
      child: selected
          ? Icon(Icons.check_rounded, size: 16, color: tokens.onAccent)
          : null,
    );
  }
}

/// Avatar + name chip in the picker selection strip, with a remove badge.
class IsmChatPickerChip extends StatelessWidget {
  const IsmChatPickerChip({
    super.key,
    required this.avatar,
    required this.label,
    required this.onRemove,
  });

  final Widget avatar;
  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final style = IsmChatPickerStyle.of(context);
    final tokens = style.tokens;
    return Semantics(
      button: true,
      label: label,
      child: IsmChatTapHandler(
        onTap: onRemove,
        child: SizedBox(
          width: 60,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox.square(dimension: 48, child: avatar),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: tokens.textSecondary,
                        shape: BoxShape.circle,
                        border: Border.all(color: style.background, width: 2),
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 12,
                        color: style.background,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: tokens.micro.copyWith(color: tokens.textPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom strip with the selected chips and the confirm button.
class IsmChatPickerSelectionBar extends StatelessWidget {
  const IsmChatPickerSelectionBar({
    super.key,
    required this.chips,
    required this.action,
  });

  final List<Widget> chips;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final style = IsmChatPickerStyle.of(context);
    return Material(
      color: style.background,
      child: SafeArea(
        top: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: style.theme.dividerColor)),
          ),
          child: SizedBox(
            height: 96,
            child: Row(
              children: [
                Expanded(
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    itemCount: chips.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, index) => chips[index],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: action,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Accent confirm / send button for pickers.
class IsmChatPickerConfirmButton extends StatelessWidget {
  const IsmChatPickerConfirmButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.heroTag,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final tokens = IsmChatDesignTokens.of(context);
    return FloatingActionButton(
      heroTag: heroTag,
      tooltip: tooltip,
      elevation: 0,
      highlightElevation: 0,
      shape: const CircleBorder(),
      backgroundColor: tokens.accent,
      onPressed: onPressed,
      child: Icon(icon, color: tokens.onAccent),
    );
  }
}
