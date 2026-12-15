import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart'
    show IsmChatAttachmentCardTheme, IsmChatStrings;
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/inline_gallery_controller.dart';
import 'package:photo_manager/photo_manager.dart' show AssetEntity, AssetType;

/// Picked assets, in pick order.
class IsmGallerySelection extends ChangeNotifier {
  final List<AssetEntity> _items = [];

  List<AssetEntity> get items => List.unmodifiable(_items);

  int get length => _items.length;

  bool get isEmpty => _items.isEmpty;

  /// 0-based pick order of [asset], or -1.
  int indexOf(AssetEntity asset) => _items.indexWhere((e) => e.id == asset.id);

  /// Adds or removes [asset]. Returns false (and changes nothing) when
  /// adding would exceed [max].
  bool toggle(AssetEntity asset, int max) {
    final index = indexOf(asset);
    if (index >= 0) {
      _items.removeAt(index);
    } else {
      if (_items.length >= max) return false;
      _items.add(asset);
    }
    notifyListeners();
    return true;
  }

  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }
}

/// Spacing between gallery thumbnails.
const double kIsmGalleryGridSpacing = 2;

/// Thumbnails per row.
const int kIsmGalleryGridColumns = 4;

/// Square cell edge for a grid [width] wide.
double ismGalleryCellExtent(double width) =>
    (width - kIsmGalleryGridSpacing * (kIsmGalleryGridColumns - 1)) /
    kIsmGalleryGridColumns;

/// Grid of one album's photos and videos (newest first), paged as it
/// scrolls. Drives the sheet through [controller].
class IsmGalleryGrid extends StatelessWidget {
  const IsmGalleryGrid({
    required this.feed,
    required this.controller,
    required this.selection,
    required this.openness,
    required this.theme,
    required this.maxSelection,
    required this.onOpen,
    required this.onToggle,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final IsmChatGalleryFeed? feed;
  final ScrollController controller;
  final IsmGallerySelection selection;

  /// Sheet expansion (0 strip .. 1 open): fades the selection circles.
  final Animation<double> openness;

  final IsmChatAttachmentCardTheme theme;
  final int maxSelection;

  /// Tap with nothing selected: send this one asset.
  final ValueChanged<AssetEntity> onOpen;

  /// Long press, circle tap, or tap while selecting.
  final ValueChanged<AssetEntity> onToggle;

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final cell = ismGalleryCellExtent(constraints.maxWidth);
          final thumbPx = math
              .min(cell * MediaQuery.devicePixelRatioOf(context), 256.0)
              .round()
              .clamp(64, 256);
          final feed = this.feed;
          if (feed == null) return _placeholderGrid();
          return ListenableBuilder(
            listenable: feed,
            builder: (context, _) {
              if (!feed.isLoaded) return _placeholderGrid();
              if (feed.total == 0) {
                return ListView(
                  controller: controller,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: padding.add(const EdgeInsets.all(32)),
                  children: [
                    Text(
                      IsmChatStrings.galleryEmpty,
                      textAlign: TextAlign.center,
                      style: theme.secondaryTextStyle,
                    ),
                  ],
                );
              }
              return GridView.builder(
                controller: controller,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: padding,
                addAutomaticKeepAlives: false,
                gridDelegate: _delegate,
                itemCount: feed.total,
                itemBuilder: (context, index) {
                  final asset = feed.assetAt(index);
                  if (asset == null) return _Placeholder(theme: theme);
                  return IsmGalleryThumbnailCell(
                    key: ValueKey(asset.id),
                    asset: asset,
                    thumbPx: thumbPx,
                    source: IsmChatInlineGallery.instance.source,
                    selection: selection,
                    openness: openness,
                    theme: theme,
                    maxSelection: maxSelection,
                    onOpen: onOpen,
                    onToggle: onToggle,
                  );
                },
              );
            },
          );
        },
      );

  static const _delegate = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: kIsmGalleryGridColumns,
    mainAxisSpacing: kIsmGalleryGridSpacing,
    crossAxisSpacing: kIsmGalleryGridSpacing,
  );

  Widget _placeholderGrid() => GridView.builder(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        gridDelegate: _delegate,
        itemCount: kIsmGalleryGridColumns * 3,
        itemBuilder: (_, __) => _Placeholder(theme: theme),
      );
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.theme});

  final IsmChatAttachmentCardTheme theme;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: theme.thumbnailPlaceholderColor ?? Colors.black12);
}

/// One thumbnail: image, video duration, selection badge.
class IsmGalleryThumbnailCell extends StatelessWidget {
  const IsmGalleryThumbnailCell({
    required this.asset,
    required this.thumbPx,
    required this.source,
    required this.selection,
    required this.openness,
    required this.theme,
    required this.maxSelection,
    required this.onOpen,
    required this.onToggle,
    super.key,
  });

  final AssetEntity asset;
  final int thumbPx;
  final IsmChatGalleryDataSource source;
  final IsmGallerySelection selection;
  final Animation<double> openness;
  final IsmChatAttachmentCardTheme theme;
  final int maxSelection;
  final ValueChanged<AssetEntity> onOpen;
  final ValueChanged<AssetEntity> onToggle;

  bool get _isVideo => asset.type == AssetType.video;

  @override
  Widget build(BuildContext context) {
    final image = RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: theme.thumbnailPlaceholderColor ?? Colors.black12,
          ),
          Image(
            image: IsmChatGalleryThumbnail(asset, thumbPx, source),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            filterQuality: FilterQuality.low,
            excludeFromSemantics: true,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            frameBuilder: (_, child, frame, sync) => sync
                ? child
                : AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: const Duration(milliseconds: 150),
                    child: child,
                  ),
          ),
          if (_isVideo) _VideoBadge(asset: asset, theme: theme),
        ],
      ),
    );
    return ListenableBuilder(
      listenable: selection,
      child: image,
      builder: (context, image) {
        final order = selection.indexOf(asset);
        final selected = order >= 0;
        final selecting = !selection.isEmpty;
        final full = selection.length >= maxSelection;
        return Semantics(
          button: true,
          selected: selected,
          label: _isVideo ? 'Video' : 'Photo',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => selecting ? onToggle(asset) : onOpen(asset),
            onLongPress: () => onToggle(asset),
            child: Stack(
              fit: StackFit.expand,
              children: [
                image!,
                if (selected)
                  const ColoredBox(color: Color(0x33FFFFFF))
                else if (full)
                  const ColoredBox(color: Color(0x80000000)),
                Positioned(
                  top: 0,
                  right: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    // At the strip the circle is hidden: a tap opens.
                    onTap: () => openness.value >= 0.5 || selecting
                        ? onToggle(asset)
                        : onOpen(asset),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: selected
                          ? _OrderBadge(order: order + 1, theme: theme)
                          : FadeTransition(
                              opacity: selecting
                                  ? const AlwaysStoppedAnimation(1)
                                  : openness,
                              child: const _EmptyCircle(),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

const double _badgeSize = 22;

class _OrderBadge extends StatelessWidget {
  const _OrderBadge({required this.order, required this.theme});

  final int order;
  final IsmChatAttachmentCardTheme theme;

  @override
  Widget build(BuildContext context) => Container(
        width: _badgeSize,
        height: _badgeSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.selectionColor,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
        ),
        child: Text(
          '$order',
          style: theme.selectionTextStyle,
          textScaler: TextScaler.noScaling,
        ),
      );
}

class _EmptyCircle extends StatelessWidget {
  const _EmptyCircle();

  @override
  Widget build(BuildContext context) => Container(
        width: _badgeSize,
        height: _badgeSize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0x33000000),
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 2)],
        ),
      );
}

class _VideoBadge extends StatelessWidget {
  const _VideoBadge({required this.asset, required this.theme});

  final AssetEntity asset;
  final IsmChatAttachmentCardTheme theme;

  static String _format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0x8C000000)],
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.videocam_rounded, size: 14, color: Colors.white),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  _format(asset.videoDuration),
                  style: theme.durationTextStyle,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  textScaler: TextScaler.noScaling,
                ),
              ),
            ],
          ),
        ),
      );
}
