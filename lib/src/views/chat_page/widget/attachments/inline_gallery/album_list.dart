import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart'
    show IsmChatAttachmentCardTheme, IsmChatStrings;
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/inline_gallery_controller.dart';
import 'package:photo_manager/photo_manager.dart' show AssetPathEntity;

/// Albums tab: cover, name and item count per album.
class IsmGalleryAlbumList extends StatelessWidget {
  const IsmGalleryAlbumList({
    required this.gallery,
    required this.controller,
    required this.theme,
    required this.onOpen,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final IsmChatInlineGallery gallery;
  final ScrollController controller;
  final IsmChatAttachmentCardTheme theme;
  final ValueChanged<AssetPathEntity> onOpen;
  final EdgeInsets padding;

  static const double _rowHeight = 76;
  static const double _cover = 60;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: gallery,
        builder: (context, _) {
          final albums = gallery.albums;
          if (albums == null) {
            return ListView(
              controller: controller,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: padding.add(const EdgeInsets.all(32)),
              children: const [
                Center(child: CircularProgressIndicator.adaptive()),
              ],
            );
          }
          final thumbPx =
              (_cover * MediaQuery.devicePixelRatioOf(context)).round();
          return ListView.builder(
            controller: controller,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: padding,
            itemExtent: _rowHeight,
            itemCount: albums.length,
            itemBuilder: (context, index) {
              final album = albums[index];
              final count = gallery.albumCount(album);
              final cover = gallery.albumCover(album);
              return InkWell(
                key: ValueKey('ism-gallery-album-${album.id}'),
                onTap: () => onOpen(album),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox.square(
                          dimension: _cover,
                          child: ColoredBox(
                            color: theme.thumbnailPlaceholderColor ??
                                Colors.black12,
                            child: cover == null
                                ? null
                                : Image(
                                    image: IsmChatGalleryThumbnail(
                                      cover,
                                      thumbPx,
                                      gallery.source,
                                    ),
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                    excludeFromSemantics: true,
                                    errorBuilder: (_, __, ___) =>
                                        const SizedBox.shrink(),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              album.name,
                              style: theme.headerTextStyle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              count == null
                                  ? ' '
                                  : IsmChatStrings.galleryAlbumItems(count),
                              style: theme.secondaryTextStyle,
                              maxLines: 1,
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: theme.secondaryTextStyle?.color,
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
}
