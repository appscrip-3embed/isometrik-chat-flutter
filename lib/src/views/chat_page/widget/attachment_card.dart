import 'package:camera/camera.dart' show XFile;
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/inline_gallery_panel.dart';

/// Attachment tiles (icon in a pill, label below), shared by the inline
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
    this.physics,
    super.key,
  });

  /// Called with the tapped attachment type.
  final ValueChanged<IsmChatAttachmentType> onSelected;

  /// True in the bottom sheet (sizes to its tiles); false in the panel
  /// (fills the keyboard area and scrolls when tiles overflow).
  final bool shrinkWrap;

  final EdgeInsetsGeometry? padding;

  /// Scroll physics of the grid; null for the platform default.
  final ScrollPhysics? physics;

  /// Pill size behind each icon.
  static double get tileWidth => IsmChatDimens.sixty;
  static double get tileHeight => IsmChatDimens.forty;

  static double get _labelGap => IsmChatDimens.six;
  static double get _rowGap => IsmChatDimens.sixteen;

  static List<IsmChatBottomSheetAttachmentModel> _visibleAttachments() {
    if (!IsmChatUtility.chatPageControllerRegistered) return const [];
    final allowed = IsmChatProperties.chatPageProperties.attachments;
    return IsmChatUtility.chatPageController.attachments
        .where((e) => allowed.contains(e.attachmentType))
        .toList();
  }

  static int get _perLine {
    final perLine = IsmChatProperties
            .chatPageProperties.attachmentConfig?.attachmentShowperLine ??
        IsmChatConstants.attachmentShowLine;
    return perLine < 1 ? 1 : perLine;
  }

  /// One label line with the real font metrics and text scale, so tiles
  /// never overflow their grid cell.
  static double _labelHeight(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: 'Ag', style: style),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final height = painter.height.ceilToDouble();
    painter.dispose();
    return height;
  }

  /// Height of all tile rows, without padding.
  static double tilesHeight(BuildContext context) {
    final theme = IsmChatThemeResolver.attachmentCardFromConfig(context);
    final count = _visibleAttachments().length;
    if (count == 0) return 0;
    final rows = (count / _perLine).ceil();
    final rowExtent =
        tileHeight + _labelGap + _labelHeight(context, theme.labelTextStyle);
    return rows * rowExtent + (rows - 1) * _rowGap;
  }

  @override
  Widget build(BuildContext context) {
    final theme = IsmChatThemeResolver.attachmentCardFromConfig(context);
    final attachments = _visibleAttachments();
    final labelHeight = _labelHeight(context, theme.labelTextStyle);

    return GridView.builder(
      shrinkWrap: shrinkWrap,
      padding: padding,
      physics: physics,
      itemCount: attachments.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _perLine,
        crossAxisSpacing: IsmChatDimens.eight,
        mainAxisSpacing: _rowGap,
        mainAxisExtent: tileHeight + _labelGap + labelHeight,
      ),
      itemBuilder: (_, index) {
        final attachment = attachments[index];
        return _AttachmentTile(
          key: Key('ism-attachment-tile-${attachment.attachmentType.name}'),
          attachment: attachment,
          theme: theme,
          labelGap: _labelGap,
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
    required this.labelGap,
    required this.onTap,
    super.key,
  });

  final IsmChatBottomSheetAttachmentModel attachment;
  final IsmChatAttachmentCardTheme theme;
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
                height: IsmChatAttachmentGrid.tileHeight,
                width: IsmChatAttachmentGrid.tileWidth,
                decoration: BoxDecoration(
                  color: theme.tileColor,
                  borderRadius: BorderRadius.circular(
                    theme.tileBorderRadius ?? IsmChatAttachmentGrid.tileHeight,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  attachment.icon,
                  size: IsmChatDimens.twentyFour,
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
/// sizes it to the keyboard height.
///
/// A grab handle sits above the tiles; dragging the panel down closes it.
/// With [AttachmentConfig.showInlineGallery] on (iOS / Android, photo access
/// granted) recent photos peek below the tiles and drag up into a full
/// gallery with Photos / Albums and multi-select.
class IsmChatAttachmentBoard extends StatelessWidget {
  const IsmChatAttachmentBoard({
    required this.onSelected,
    this.onAssetsPicked,
    this.onClose,
    super.key,
  });

  /// Usually [IsmChatPageController.onAttachmentBoardItemTapped] (or the
  /// thread controller's), which closes the panel and starts the flow.
  final ValueChanged<IsmChatAttachmentType> onSelected;

  /// Photos / videos picked in the inline gallery. Defaults to
  /// [IsmChatPageController.openInlineGalleryAssets].
  final ValueChanged<List<XFile>>? onAssetsPicked;

  /// Closes the panel (drag down, after sending from the gallery). Defaults
  /// to [IsmChatPageController.closeComposerPanels].
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => IsmChatAttachmentPanel(
        onSelected: onSelected,
        onAssetsPicked: onAssetsPicked ??
            (files) {
              if (!IsmChatUtility.chatPageControllerRegistered) return;
              IsmChatUtility.chatPageController.openInlineGalleryAssets(files);
            },
        onClose: onClose ??
            () {
              if (!IsmChatUtility.chatPageControllerRegistered) return;
              IsmChatUtility.chatPageController.closeComposerPanels();
            },
      );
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
