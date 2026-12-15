import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart'
    show IsmChatAttachmentCardTheme, IsmChatStrings;

/// Height of the expanded gallery's header (grabber + controls).
const double kIsmGalleryHeaderHeight = 68;

/// Height of the selection bar, above the bottom safe area.
const double kIsmGallerySelectionBarHeight = 64;

/// What the expanded gallery shows.
enum IsmGalleryView { photos, albums, album }

/// Grabber, close / back button, Photos | Albums switch (or the album name),
/// and "Manage" with limited photo access. Vertical drags move the sheet.
class IsmGallerySheetHeader extends StatelessWidget {
  const IsmGallerySheetHeader({
    required this.theme,
    required this.view,
    required this.onClose,
    required this.onBack,
    required this.onTab,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    this.albumName,
    this.onManage,
    super.key,
  });

  final IsmChatAttachmentCardTheme theme;
  final IsmGalleryView view;
  final String? albumName;
  final VoidCallback onClose;
  final VoidCallback onBack;
  final ValueChanged<IsmGalleryView> onTab;

  /// Non-null with limited photo access.
  final VoidCallback? onManage;

  final VoidCallback onDragStart;
  final ValueChanged<double> onDragUpdate;
  final ValueChanged<double> onDragEnd;

  @override
  Widget build(BuildContext context) {
    final inAlbum = view == IsmGalleryView.album;
    final iconColor = theme.headerIconColor;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => onDragStart(),
      onVerticalDragUpdate: (d) => onDragUpdate(d.delta.dy),
      onVerticalDragEnd: (d) => onDragEnd(d.velocity.pixelsPerSecond.dy),
      onVerticalDragCancel: () => onDragEnd(0),
      child: SizedBox(
        height: kIsmGalleryHeaderHeight,
        child: Column(
          children: [
            const SizedBox(height: 6),
            Container(
              width: 36,
              height: 5,
              decoration: BoxDecoration(
                color: theme.handleColor,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (inAlbum)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 56),
                        child: Text(
                          albumName ?? '',
                          style: theme.headerTextStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    else
                      _Segments(
                        theme: theme,
                        index: view == IsmGalleryView.photos ? 0 : 1,
                        onChanged: (i) => onTab(
                          i == 0
                              ? IsmGalleryView.photos
                              : IsmGalleryView.albums,
                        ),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: _CircleButton(
                        key: Key(
                          inAlbum ? 'ism-gallery-back' : 'ism-gallery-close',
                        ),
                        color: theme.segmentBackgroundColor,
                        tooltip: inAlbum
                            ? IsmChatStrings.galleryBack
                            : IsmChatStrings.galleryClose,
                        onTap: inAlbum ? onBack : onClose,
                        child: Icon(
                          inAlbum
                              ? Icons.arrow_back_ios_new_rounded
                              : Icons.close_rounded,
                          size: inAlbum ? 18 : 22,
                          color: iconColor,
                        ),
                      ),
                    ),
                    if (onManage != null)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          key: const Key('ism-gallery-manage'),
                          onPressed: onManage,
                          style: TextButton.styleFrom(
                            foregroundColor: theme.selectionColor,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(44, 40),
                          ),
                          child: Text(IsmChatStrings.galleryManageAccess),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.color,
    required this.tooltip,
    required this.onTap,
    required this.child,
    super.key,
  });

  final Color? color;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: child,
          ),
        ),
      );
}

/// Photos | Albums pill switch.
class _Segments extends StatelessWidget {
  const _Segments({
    required this.theme,
    required this.index,
    required this.onChanged,
  });

  final IsmChatAttachmentCardTheme theme;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final labels = [IsmChatStrings.photos, IsmChatStrings.albums];
    return Container(
      width: 200,
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: theme.segmentBackgroundColor,
        borderRadius: BorderRadius.circular(19),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: index == 0
                ? AlignmentDirectional.centerStart.resolve(
                    Directionality.of(context),
                  )
                : AlignmentDirectional.centerEnd.resolve(
                    Directionality.of(context),
                  ),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.segmentThumbColor,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    child: GestureDetector(
                      key: Key(i == 0
                          ? 'ism-gallery-tab-photos'
                          : 'ism-gallery-tab-albums'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: Center(
                        child: Text(
                          labels[i],
                          style: theme.segmentTextStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "N selected" and the send button.
class IsmGallerySelectionBar extends StatelessWidget {
  const IsmGallerySelectionBar({
    required this.theme,
    required this.count,
    required this.onSend,
    super.key,
  });

  final IsmChatAttachmentCardTheme theme;
  final int count;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return Material(
      color: theme.bottomBarColor,
      elevation: 8,
      shadowColor: const Color(0x33000000),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 12, bottom),
        child: SizedBox(
          height: kIsmGallerySelectionBarHeight,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  IsmChatStrings.gallerySelectedCount(count),
                  style: theme.headerTextStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Semantics(
                button: true,
                label: IsmChatStrings.gallerySend,
                child: GestureDetector(
                  key: const Key('ism-gallery-send'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onSend,
                  child: Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.selectionColor,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.send_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
