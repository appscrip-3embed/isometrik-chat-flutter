import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Attachment tiles (icon in a circle, label below), shared by the inline
/// panel ([IsmChatAttachmentBoard]) and the bottom sheet
/// ([IsmChatAttachmentCard]).
///
/// Tiles come from [IsmChatPageController.attachments] in that order, filtered
/// by [IsmChatPageProperties.attachments]. Columns follow
/// [AttachmentConfig.attachmentShowperLine]. Colors come from
/// [IsmChatThemeResolver.attachmentCardFromConfig].
class IsmChatAttachmentGrid extends StatelessWidget {
  const IsmChatAttachmentGrid({
    required this.onSelected,
    this.shrinkWrap = false,
    this.padding,
    super.key,
  });

  /// Called with the tapped attachment type.
  final ValueChanged<IsmChatAttachmentType> onSelected;

  /// True in the bottom sheet (sizes to its tiles); false in the panel
  /// (fills the keyboard area and scrolls when tiles overflow).
  final bool shrinkWrap;

  final EdgeInsetsGeometry? padding;

  static List<IsmChatBottomSheetAttachmentModel> _visibleAttachments() {
    if (!IsmChatUtility.chatPageControllerRegistered) return const [];
    final allowed = IsmChatProperties.chatPageProperties.attachments;
    return IsmChatUtility.chatPageController.attachments
        .where((e) => allowed.contains(e.attachmentType))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = IsmChatThemeResolver.attachmentCardFromConfig(context);
    final attachments = _visibleAttachments();
    final perLine = IsmChatProperties
            .chatPageProperties.attachmentConfig?.attachmentShowperLine ??
        IsmChatConstants.attachmentShowLine;
    final tileSize = IsmChatDimens.sixty;
    final labelGap = IsmChatDimens.eight;
    // Measure one label line with the real font metrics and text scale so
    // tiles never overflow their grid cell.
    final labelPainter = TextPainter(
      text: TextSpan(text: 'Ag', style: theme.labelTextStyle),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final labelHeight = labelPainter.height.ceilToDouble();
    labelPainter.dispose();

    return GridView.builder(
      shrinkWrap: shrinkWrap,
      padding: padding,
      itemCount: attachments.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: perLine < 1 ? 1 : perLine,
        crossAxisSpacing: IsmChatDimens.eight,
        mainAxisSpacing: IsmChatDimens.twenty,
        mainAxisExtent: tileSize + labelGap + labelHeight,
      ),
      itemBuilder: (_, index) {
        final attachment = attachments[index];
        return _AttachmentTile(
          key: Key('ism-attachment-tile-${attachment.attachmentType.name}'),
          attachment: attachment,
          theme: theme,
          tileSize: tileSize,
          labelGap: labelGap,
          onTap: () => onSelected(attachment.attachmentType),
        );
      },
    );
  }
}

class _AttachmentTile extends StatelessWidget {
  const _AttachmentTile({
    required this.attachment,
    required this.theme,
    required this.tileSize,
    required this.labelGap,
    required this.onTap,
    super.key,
  });

  final IsmChatBottomSheetAttachmentModel attachment;
  final IsmChatAttachmentCardTheme theme;
  final double tileSize;
  final double labelGap;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: IsmChatTapHandler(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: tileSize,
                width: tileSize,
                decoration: BoxDecoration(
                  color: theme.tileColor,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  attachment.icon,
                  size: tileSize / 2,
                  color: theme.iconColors?[attachment.attachmentType] ??
                      attachment.backgroundColor,
                ),
              ),
              SizedBox(height: labelGap),
              Flexible(
                child: Text(
                  attachment.label,
                  style: theme.labelTextStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      );
}

/// Inline attachment panel shown in the keyboard area below the mobile
/// composer (WhatsApp style). Host it in [IsmChatComposerPanelSlot], which
/// sizes it to the keyboard height; the grid scrolls if tiles overflow.
class IsmChatAttachmentBoard extends StatelessWidget {
  const IsmChatAttachmentBoard({required this.onSelected, super.key});

  /// Usually [IsmChatPageController.onAttachmentBoardItemTapped] (or the
  /// thread controller's), which closes the panel and starts the flow.
  final ValueChanged<IsmChatAttachmentType> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = IsmChatThemeResolver.attachmentCardFromConfig(context);
    final radius = Radius.circular(IsmChatDimens.twentyFour);
    return Container(
      key: const Key('ism-attachment-board'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.backgroundColor,
        borderRadius: BorderRadius.vertical(top: radius),
        border: theme.borderColor == null
            ? null
            : Border.all(color: theme.borderColor!, width: 0.5),
      ),
      child: IsmChatAttachmentGrid(
        onSelected: onSelected,
        padding: EdgeInsets.fromLTRB(
          IsmChatDimens.sixteen,
          IsmChatDimens.twentyFour,
          IsmChatDimens.sixteen,
          MediaQuery.viewPaddingOf(context).bottom + IsmChatDimens.sixteen,
        ),
      ),
    );
  }
}

/// Attachment picker bottom sheet content, used by
/// [IsmChatPageController.openAttachmentPicker] (host custom composers and
/// the web thread composer). Pops the sheet with the tapped type.
///
/// Uses [IsmChatThemeResolver.attachmentCardFromConfig]; omit theme in app
/// config for SDK light/dark defaults.
class IsmChatAttachmentCard extends StatelessWidget {
  const IsmChatAttachmentCard({super.key});

  @Deprecated('No longer used: the attachment grid sizes itself.')
  double getWidgetHight() {
    var maxPerLine = IsmChatProperties
            .chatPageProperties.attachmentConfig?.attachmentShowperLine ??
        IsmChatConstants.attachmentShowLine;
    var height = IsmChatProperties
            // ignore: deprecated_member_use_from_same_package
            .chatPageProperties
            .attachmentConfig
            ?.attachmentHight ??
        // ignore: deprecated_member_use_from_same_package
        IsmChatConstants.attachmentHight;
    var result =
        (IsmChatProperties.chatPageProperties.attachments.length / maxPerLine)
            .ceil();
    return (result * height).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final cardTheme = IsmChatThemeResolver.attachmentCardFromConfig(context);
    return ColoredBox(
      color: cardTheme.backgroundColor,
      child: SafeArea(
        child: IsmChatAttachmentGrid(
          shrinkWrap: true,
          padding: EdgeInsets.fromLTRB(
            IsmChatDimens.sixteen,
            IsmChatDimens.twentyFour,
            IsmChatDimens.sixteen,
            IsmChatDimens.sixteen,
          ),
          // Return the tapped attachment type as the bottom sheet result
          // instead of firing the action here. The caller
          // (`openAttachmentPicker`) waits for the sheet to fully dismiss
          // before invoking `onBottomAttachmentTapped`. Launching a native
          // picker (gallery/camera) while the sheet is still animating out
          // causes a visible flicker on iOS.
          onSelected: (type) =>
              IsmChatRoute.goBack<IsmChatAttachmentType>(type),
        ),
      ),
    );
  }
}
