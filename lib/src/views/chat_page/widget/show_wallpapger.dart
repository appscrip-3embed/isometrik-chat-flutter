import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class ImsChatShowWallpaper extends StatefulWidget {
  const ImsChatShowWallpaper({
    super.key,
  });

  @override
  State<ImsChatShowWallpaper> createState() => _ImsChatShowWallpaperState();
}

class _ImsChatShowWallpaperState extends State<ImsChatShowWallpaper>
    with TickerProviderStateMixin {
  late TabController _tabController;

  final conversationController = IsmChatUtility.conversationController;
  final chatPageController = IsmChatUtility.chatPageController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  bool get _hasWallpaper =>
      chatPageController.backgroundColor.isNotEmpty ||
      chatPageController.backgroundImage.isNotEmpty;

  Future<void> _removeWallpaper() async {
    IsmChatUtility.showLoader();
    var assetList =
        conversationController.userDetails?.metaData?.assetList ?? [];
    var assetIndex = assetList.indexWhere((e) =>
        e.keys.contains(chatPageController.conversation?.conversationId));
    assetList.removeAt(assetIndex);
    await conversationController.updateUserData(
      metaData: {'assetList': assetList},
    );
    IsmChatUtility.closeLoader();
    await conversationController.getUserData(isLoading: true);
    chatPageController.backgroundColor = '';
    chatPageController.backgroundImage = '';
    IsmChatRoute.goBack();
  }

  Future<void> _openPreview(BuildContext context, Widget preview) async {
    if (IsmChatResponsive.isWeb(
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context)) {
      await IsmChatContextWidget.showDialogContext(
        content: IsmChatPageDailog(child: preview),
      );
    } else {
      await IsmChatRoute.goToRoute(preview);
    }
  }

  Future<void> _pickFromGallery(BuildContext context) async {
    IsmChatRoute.goBack();
    var file = await IsmChatUtility.pickMedia(
      ImageSource.gallery,
    );
    if (file.isNotEmpty) {
      if (!context.mounted) return;
      await _openPreview(
        context,
        IsmChatWallpaperPreview(
          assetSrNo: 100,
          backgroundColor: '',
          imagePath: file.first,
        ),
      );
    }
  }

  static const _gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 3,
    crossAxisSpacing: 8,
    mainAxisSpacing: 8,
    childAspectRatio: .72,
  );

  @override
  Widget build(BuildContext context) {
    final tokens = IsmChatDesignTokens.of(context);
    final dialogTheme = IsmChatThemeResolver.dialogFromConfig(context);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: Material(
        color: dialogTheme.backgroundColor,
        child: SizedBox(
          height: IsmChatDimens.percentHeight(.6),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.textTertiary.withValues(alpha: .4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    IsmChatDesignTokens.gutter,
                    4,
                    4,
                    0,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          IsmChatStrings.wallpaper,
                          style: tokens.title,
                        ),
                      ),
                      IconButton(
                        onPressed: IsmChatRoute.goBack,
                        icon: Icon(
                          Icons.close_rounded,
                          color: IsmChatConfig
                                  .chatTheme.chatPageHeaderTheme?.iconColor ??
                              tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    IsmChatDesignTokens.gutter,
                    4,
                    IsmChatDesignTokens.gutter,
                    4,
                  ),
                  child: IsmChatSegmentedTabs(
                    controller: _tabController,
                    labels: [IsmChatStrings.photos, IsmChatStrings.colors],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      conversationController.backgroundImage.isEmpty
                          ? const IsmChatLoadingDialog()
                          : GridView.builder(
                              cacheExtent: 999999,
                              padding: const EdgeInsets.all(
                                IsmChatDesignTokens.gutter,
                              ),
                              itemCount: conversationController
                                      .backgroundImage.length +
                                  1,
                              addAutomaticKeepAlives: true,
                              gridDelegate: _gridDelegate,
                              itemBuilder: (context, index) {
                                if (index == 0) {
                                  return _MyPhotosTile(
                                    onTap: () => _pickFromGallery(context),
                                  );
                                }
                                var image = conversationController
                                    .backgroundImage[index - 1];
                                final path =
                                    '${IsmChatAssets.backgroundImages}/${image.path!}';
                                return _WallpaperTile(
                                  selected:
                                      chatPageController.backgroundImage ==
                                          path,
                                  onTap: () => _openPreview(
                                    context,
                                    IsmChatWallpaperPreview(
                                      assetSrNo: image.srNo,
                                      backgroundColor: '',
                                      imagePath: XFile(path),
                                    ),
                                  ),
                                  child: _BackgroundImage(image: image),
                                );
                              },
                            ),
                      conversationController.backgroundColor.isEmpty
                          ? const IsmChatLoadingDialog()
                          : GridView.builder(
                              padding: const EdgeInsets.all(
                                IsmChatDesignTokens.gutter,
                              ),
                              itemCount:
                                  conversationController.backgroundColor.length,
                              gridDelegate: _gridDelegate,
                              itemBuilder: (context, index) {
                                var color = conversationController
                                    .backgroundColor[index];
                                return _WallpaperTile(
                                  selected: color.color != null &&
                                      chatPageController.backgroundColor ==
                                          color.color,
                                  onTap: () => _openPreview(
                                    context,
                                    IsmChatWallpaperPreview(
                                      backgroundColor: color.color,
                                      imagePath: null,
                                      assetSrNo: color.srNo,
                                    ),
                                  ),
                                  child: ColoredBox(
                                    color: color.color?.toColor ??
                                        Colors.transparent,
                                  ),
                                );
                              },
                            ),
                    ],
                  ),
                ),
                if (_hasWallpaper) ...[
                  Divider(height: 1, thickness: .5, color: tokens.hairline),
                  IsmChatSettingsTile(
                    icon: Icons.delete_outline_rounded,
                    title: IsmChatStrings.removeWallpaper,
                    destructive: true,
                    onTap: _removeWallpaper,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded wallpaper thumbnail with an accent ring + tick when it is the
/// conversation's current wallpaper.
class _WallpaperTile extends StatelessWidget {
  const _WallpaperTile({
    required this.child,
    required this.selected,
    required this.onTap,
  });

  final Widget child;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = IsmChatDesignTokens.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: IsmChatTapHandler(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: EdgeInsets.all(selected ? 3 : 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? tokens.accent : tokens.hairline,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(selected ? 10 : 13),
                child: child,
              ),
              if (selected)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: tokens.accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: tokens.onAccent,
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

/// First grid tile: pick a wallpaper from the device gallery.
class _MyPhotosTile extends StatelessWidget {
  const _MyPhotosTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = IsmChatDesignTokens.of(context);
    return Semantics(
      button: true,
      label: IsmChatStrings.myPhotos,
      excludeSemantics: true,
      child: Material(
        color: tokens.accentSoft,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.add_photo_alternate_outlined,
                size: 28,
                color: tokens.accent,
              ),
              const SizedBox(height: 6),
              Text(
                IsmChatStrings.myPhotos,
                style: tokens.footnote.copyWith(
                  color: tokens.accent,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BackgroundImage extends StatefulWidget {
  const _BackgroundImage({
    required this.image,
  });

  final BackGroundAsset image;

  @override
  State<_BackgroundImage> createState() => _BackgroundImageState();
}

class _BackgroundImageState extends State<_BackgroundImage>
    with AutomaticKeepAliveClientMixin<_BackgroundImage> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Image.asset(
      '${IsmChatAssets.backgroundImages}/${widget.image.path!}',
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        IsmChatLog.error(error, stackTrace);
        return const SizedBox.shrink();
      },
    );
  }
}
