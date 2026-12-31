import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart' show XFile;
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/album_list.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/gallery_grid.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/gallery_sheet.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/gallery_sheet_scroll.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/inline_gallery_controller.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/composer_panel_slot.dart'
    show IsmChatComposerPanelHandle, IsmChatComposerPanelScope;
import 'package:photo_manager/photo_manager.dart'
    show AssetEntity, AssetPathEntity;

/// Body of [IsmChatAttachmentBoard]: grab handle and tiles in the composer
/// slot, plus (with [AttachmentConfig.showInlineGallery]) the gallery sheet.
///
/// The sheet lives in the route's [Overlay] and follows the panel with a
/// [LayerLink], so it slides with the panel, rises over the composer and
/// messages when dragged up, and is covered by routes pushed later. At rest
/// its top row is the photo strip under the tiles; the strip and the open
/// gallery are the same scroll view, so a drag flows from one to the other.
class IsmChatAttachmentPanel extends StatefulWidget {
  const IsmChatAttachmentPanel({
    required this.onSelected,
    required this.onAssetsPicked,
    required this.onClose,
    super.key,
  });

  final ValueChanged<IsmChatAttachmentType> onSelected;
  final ValueChanged<List<XFile>> onAssetsPicked;
  final VoidCallback onClose;

  @override
  State<IsmChatAttachmentPanel> createState() => _IsmChatAttachmentPanelState();
}

class _IsmChatAttachmentPanelState extends State<IsmChatAttachmentPanel>
    with TickerProviderStateMixin {
  static const double _handleArea = 20;
  static const double _tilesTop = 6;
  static const double _tilesBottom = 14;

  /// Gap kept between the open sheet and the status bar.
  static const double _topGap = 8;

  late final IsmGallerySheetDriver _driver = IsmGallerySheetDriver(
    vsync: this,
    onClosePanel: () => widget.onClose(),
  )..onBegin = _onDragBegin;

  final LayerLink _link = LayerLink();
  final OverlayPortalController _portal = OverlayPortalController();
  final IsmGallerySelection _selection = IsmGallerySelection();

  late final IsmGallerySheetScrollController _photosScroll =
      IsmGallerySheetScrollController(_driver);
  late final IsmGallerySheetScrollController _albumsScroll =
      IsmGallerySheetScrollController(_driver);
  late final IsmGallerySheetScrollController _albumScroll =
      IsmGallerySheetScrollController(_driver);

  IsmChatInlineGallery? _gallery;
  IsmChatComposerPanelHandle? _panel;

  IsmGalleryView _view = IsmGalleryView.photos;
  AssetPathEntity? _album;
  IsmChatGalleryFeed? _albumFeed;

  bool _sending = false;
  bool _showGallery = false;
  double _panelHeight = 0;
  double _peekTop = 0;
  double _sheetHeight = 0;

  /// Last gallery state that changes the layout (see [_onGalleryChanged]).
  Object? _galleryKey;

  @override
  void initState() {
    super.initState();
    if (IsmChatInlineGallery.isEnabled) {
      _gallery = IsmChatInlineGallery.instance
        ..addListener(_onGalleryChanged)
        ..attach();
      _galleryKey = _layoutKey();
      IsmChatInlineGallery.registerBackHandler(_handleBack);
      _portal.show();
    }
    _driver.extent.addListener(_onExtentChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final panel = IsmChatComposerPanelScope.maybeOf(context);
    if (panel != _panel) {
      _panel?.attachmentClosing.removeListener(_onPanelClosing);
      _panel = panel?..attachmentClosing.addListener(_onPanelClosing);
      _driver.panel = panel;
    }
  }

  @override
  void dispose() {
    IsmChatInlineGallery.unregisterBackHandler(_handleBack);
    _panel?.attachmentClosing.removeListener(_onPanelClosing);
    _gallery
      ?..removeListener(_onGalleryChanged)
      ..detach();
    _driver.extent.removeListener(_onExtentChanged);
    _driver.dispose();
    _photosScroll.dispose();
    _albumsScroll.dispose();
    _albumScroll.dispose();
    _selection.dispose();
    super.dispose();
  }

  // --------------------------------------------------------------- state

  Object _layoutKey() {
    final gallery = _gallery;
    if (gallery == null) return const Object();
    return (gallery.access, gallery.accessKnown, gallery.recent);
  }

  void _onGalleryChanged() {
    final key = _layoutKey();
    if (key == _galleryKey || !mounted) return;
    _galleryKey = key;
    setState(() {});
  }

  void _onPanelClosing() {
    if ((_panel?.attachmentClosing.value ?? false) && !_driver.isAtStrip) {
      _driver.collapse();
    }
  }

  void _onExtentChanged() {
    // Back at the strip: show recents from the top next time.
    if (_driver.isAtStrip && !_driver.extent.isAnimating) _resetView();
  }

  void _resetView() {
    if (_view != IsmGalleryView.photos) {
      setState(() {
        _view = IsmGalleryView.photos;
        _album = null;
        _albumFeed = null;
      });
    }
    if (_photosScroll.hasClients && _photosScroll.positions.length == 1) {
      if (_photosScroll.offset != 0) _photosScroll.jumpTo(0);
    }
  }

  /// Back press: album -> albums, open -> strip.
  bool _handleBack() {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return false;
    }
    if (_driver.isAtStrip) return false;
    if (_view == IsmGalleryView.album) {
      _setView(IsmGalleryView.albums);
    } else {
      _collapse();
    }
    return true;
  }

  void _collapse() {
    if (_photosScroll.hasClients && _view == IsmGalleryView.photos) {
      unawaited(
        _photosScroll.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        ),
      );
    }
    _driver.collapse();
  }

  void _setView(IsmGalleryView view) {
    if (view == _view) return;
    if (view == IsmGalleryView.albums) unawaited(_gallery?.loadAlbums());
    setState(() => _view = view);
  }

  void _openAlbum(AssetPathEntity album) {
    final gallery = _gallery;
    if (gallery == null) return;
    setState(() {
      _album = album;
      _albumFeed = gallery.feedFor(album);
      _view = IsmGalleryView.album;
    });
  }

  // ------------------------------------------------------------ geometry

  /// Measures where the panel sits so the open sheet stops just below the
  /// status bar. Called when a drag starts (the panel is settled then) and
  /// after layout changes.
  void _measure() {
    if (!mounted || !_showGallery) return;
    final box = context.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null || !box.hasSize || !overlay.hasSize) {
      return;
    }
    // While the panel slides in it is lower than at rest.
    final bottom = math.min(
      box.localToGlobal(Offset(0, box.size.height), ancestor: overlay).dy,
      overlay.size.height,
    );
    final topInset = MediaQueryData.fromView(View.of(context)).padding.top;
    final max =
        math.max(bottom - _panelHeight + _peekTop - topInset - _topGap, 0.0);
    _driver.maxExtent = max;
    final height = max + _panelHeight - _peekTop;
    if ((height - _sheetHeight).abs() > 0.5) {
      setState(() => _sheetHeight = height);
    }
  }

  void _onDragBegin() {
    _measure();
    _driver.canExpand = _showGallery && View.of(context).viewInsets.bottom <= 0;
  }

  // -------------------------------------------------------------- picking

  int get _maxSelection => IsmChatConstants.maxOutboundPickerAttachments;

  /// Selects or deselects [asset]. At the strip there is no room for the
  /// send bar, so selecting there opens the sheet.
  void _toggle(AssetEntity asset) {
    if (_driver.isAtStrip) {
      _onDragBegin();
      if (!_driver.canExpand || _driver.maxExtent <= 0) {
        // The send bar cannot be shown: send this one right away.
        unawaited(_send([asset]));
        return;
      }
    }
    if (!_selection.toggle(asset, _maxSelection)) {
      IsmChatUtility.showToast(IsmChatStrings.maxPickerAttachmentsReached);
    }
    if (_driver.isAtStrip && !_selection.isEmpty) _driver.settle(open: true);
  }

  Future<void> _send(List<AssetEntity> assets) async {
    final gallery = _gallery;
    if (_sending || assets.isEmpty || gallery == null) return;
    _sending = true;
    var loaderShown = false;
    // iCloud / large videos can take a moment; quick reads show nothing.
    final loader = Timer(const Duration(milliseconds: 150), () {
      loaderShown = true;
      IsmChatUtility.showLoader();
    });
    List<XFile> files;
    try {
      files = await gallery.resolveFiles(assets);
    } catch (e, st) {
      IsmChatLog.error('Inline gallery: send failed: $e', st);
      files = const [];
    } finally {
      loader.cancel();
      if (loaderShown) IsmChatUtility.closeLoader();
    }
    if (!mounted || files.isEmpty) {
      _sending = false;
      return;
    }
    final route = ModalRoute.of(context);
    widget.onAssetsPicked(files);
    _resetWhenCovered(route);
  }

  /// Once the media preview covers the chat, drop the gallery and the panel
  /// without animation, so coming back shows the plain composer.
  void _resetWhenCovered(ModalRoute<Object?>? route) {
    final secondary = route?.secondaryAnimation;
    var done = false;
    late final AnimationStatusListener listener;
    Timer? fallback;
    void finish() {
      if (done) return;
      done = true;
      secondary?.removeStatusListener(listener);
      fallback?.cancel();
      if (!mounted) return;
      _driver.extent
        ..stop()
        ..value = 0;
      _selection.clear();
      _resetView();
      _sending = false;
      widget.onClose();
    }

    listener = (status) {
      if (status == AnimationStatus.completed) finish();
    };
    secondary?.addStatusListener(listener);
    fallback = Timer(const Duration(milliseconds: 900), finish);
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final theme = IsmChatThemeResolver.attachmentCardFromConfig(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
        final tilesHeight = IsmChatAttachmentGrid.tilesHeight(context);
        final gallery = _gallery;
        _panelHeight =
            constraints.maxHeight.isFinite ? constraints.maxHeight : 0;
        _peekTop = _handleArea + _tilesTop + tilesHeight + _tilesBottom;
        final strip = _panelHeight - _peekTop;
        final fits = constraints.maxWidth.isFinite &&
            strip >= ismGalleryCellExtent(constraints.maxWidth) * 0.6;
        final showGallery = gallery != null &&
            fits &&
            Overlay.maybeOf(context) != null &&
            (gallery.hasAccess || !gallery.accessKnown);
        if (showGallery != _showGallery) {
          _showGallery = showGallery;
          if (!showGallery) {
            _driver.maxExtent = 0;
            // Not during build: the extent listener may set state.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_showGallery) _driver.extent.value = 0;
            });
          }
        }
        if (showGallery) {
          if (_sheetHeight < strip) _sheetHeight = strip;
          WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
        }

        final grid = IsmChatAttachmentGrid(
          onSelected: widget.onSelected,
          physics: showGallery ? const NeverScrollableScrollPhysics() : null,
          padding: EdgeInsets.fromLTRB(
            IsmChatDimens.sixteen,
            _tilesTop,
            IsmChatDimens.sixteen,
            showGallery ? _tilesBottom : bottomInset + IsmChatDimens.sixteen,
          ),
        );
        final radius = Radius.circular(IsmChatDimens.twentyFour);
        final board = Container(
          key: const Key('ism-attachment-board'),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: theme.backgroundColor,
            borderRadius: BorderRadius.vertical(top: radius),
            border: theme.borderColor == null
                ? null
                : Border.all(color: theme.borderColor!, width: 0.5),
          ),
          child: Column(
            children: [
              _DragArea(
                driver: _driver,
                child: SizedBox(
                  height: _handleArea,
                  width: double.infinity,
                  child: Center(
                    child: Container(
                      key: const Key('ism-attachment-handle'),
                      width: 36,
                      height: 5,
                      decoration: BoxDecoration(
                        color: theme.handleColor,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
              if (showGallery)
                SizedBox(
                  height: _peekTop - _handleArea,
                  child: _DragArea(driver: _driver, child: grid),
                )
              else
                Expanded(child: _DragArea(driver: _driver, child: grid)),
            ],
          ),
        );
        if (gallery == null) return board;
        return OverlayPortal(
          controller: _portal,
          overlayChildBuilder: (_) => showGallery
              ? _buildGallery(theme, gallery)
              : const SizedBox.shrink(),
          child: CompositedTransformTarget(link: _link, child: board),
        );
      },
    );
  }

  Widget _buildGallery(
    IsmChatAttachmentCardTheme theme,
    IsmChatInlineGallery gallery,
  ) {
    final openness = _driver.openness;
    final screen = MediaQueryData.fromView(View.of(context));
    final barInset = kIsmGallerySelectionBarHeight + screen.viewPadding.bottom;
    final content = switch (_view) {
      IsmGalleryView.photos => IsmGalleryGrid(
          key: const ValueKey('ism-gallery-photos'),
          feed: gallery.recent,
          controller: _photosScroll,
          selection: _selection,
          theme: theme,
          maxSelection: _maxSelection,
          onToggle: _toggle,
          padding: EdgeInsets.only(bottom: barInset),
        ),
      IsmGalleryView.albums => IsmGalleryAlbumList(
          key: const ValueKey('ism-gallery-albums'),
          gallery: gallery,
          controller: _albumsScroll,
          theme: theme,
          onOpen: _openAlbum,
          padding: EdgeInsets.only(bottom: barInset),
        ),
      IsmGalleryView.album => IsmGalleryGrid(
          key: ValueKey('ism-gallery-album-${_album?.id}'),
          feed: _albumFeed,
          controller: _albumScroll,
          selection: _selection,
          theme: theme,
          maxSelection: _maxSelection,
          onToggle: _toggle,
          padding: EdgeInsets.only(bottom: barInset),
        ),
    };
    final header = IsmGallerySheetHeader(
      theme: theme,
      view: _view,
      albumName: _album?.name,
      onClose: _collapse,
      onBack: () => _setView(IsmGalleryView.albums),
      onTab: _setView,
      onManage: gallery.access == IsmChatGalleryAccess.limited
          ? () => unawaited(gallery.manageLimitedAccess())
          : null,
      onDragStart: _driver.begin,
      onDragUpdate: _driver.drag,
      onDragEnd: _driver.end,
    );
    final sheet = Material(
      color: theme.galleryBackgroundColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            top: kIsmGalleryHeaderHeight,
            child: _ShiftUp(
              openness: openness,
              distance: kIsmGalleryHeaderHeight,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: content,
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: kIsmGalleryHeaderHeight,
            child: _OpenGate(
              openness: openness,
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: openness,
                  curve: const Interval(0.5, 1),
                ),
                child: header,
              ),
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final size =
            constraints.biggest.isFinite ? constraints.biggest : screen.size;
        final panelTop = size.height - _panelHeight;
        return Stack(
          children: [
            Positioned.fill(
              child: _Scrim(
                driver: _driver,
                color: theme.scrimColor ?? IsmChatColors.attachmentScrim,
                onTap: _collapse,
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              width: size.width,
              height: size.height,
              child: CompositedTransformFollower(
                link: _link,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomLeft,
                followerAnchor: Alignment.bottomLeft,
                child: MediaQuery(
                  data: screen,
                  child: ClipRect(
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: _sheetHeight,
                          child: AnimatedBuilder(
                            animation: _driver.extent,
                            child: Semantics(
                              explicitChildNodes: true,
                              child: sheet,
                            ),
                            builder: (context, child) {
                              final t = _driver.progress;
                              final top =
                                  panelTop + _peekTop - _driver.extent.value;
                              final r = 14.0 * t;
                              return Transform.translate(
                                offset: Offset(0, top),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(r),
                                  ),
                                  child: child,
                                ),
                              );
                            },
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: _OpenGate(
                            openness: openness,
                            child: FadeTransition(
                              opacity: openness,
                              child: ListenableBuilder(
                                listenable: _selection,
                                builder: (context, _) => AnimatedSlide(
                                  offset: _selection.isEmpty
                                      ? const Offset(0, 1.2)
                                      : Offset.zero,
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  child: IsmGallerySelectionBar(
                                    theme: theme,
                                    count: _selection.length,
                                    onSend: () =>
                                        unawaited(_send(_selection.items)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Feeds vertical drags on the handle and tiles to the driver. Tile taps
/// still win when the finger does not move.
class _DragArea extends StatelessWidget {
  const _DragArea({required this.driver, required this.child});

  final IsmGallerySheetDriver driver;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragStart: (_) => driver.begin(),
        onVerticalDragUpdate: (d) => driver.drag(d.delta.dy),
        onVerticalDragEnd: (d) => driver.end(d.velocity.pixelsPerSecond.dy),
        onVerticalDragCancel: () => driver.end(0),
        child: child,
      );
}

/// Moves [child] up by [distance] at the strip (so the first row of photos
/// sits right under the tiles) and down to its place when open.
class _ShiftUp extends StatelessWidget {
  const _ShiftUp({
    required this.openness,
    required this.distance,
    required this.child,
  });

  final Animation<double> openness;
  final double distance;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: openness,
        child: child,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, -distance * (1 - openness.value)),
          child: child,
        ),
      );
}

/// Ignores touches while the sheet is less than half open.
class _OpenGate extends StatelessWidget {
  const _OpenGate({required this.openness, required this.child});

  final Animation<double> openness;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: openness,
        child: child,
        builder: (_, child) => IgnorePointer(
          ignoring: openness.value < 0.5,
          child: ExcludeSemantics(
            excluding: openness.value < 0.5,
            child: child,
          ),
        ),
      );
}

/// Dims the chat behind the open gallery; a tap collapses it.
class _Scrim extends StatelessWidget {
  const _Scrim({
    required this.driver,
    required this.color,
    required this.onTap,
  });

  final IsmGallerySheetDriver driver;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: driver.extent,
        builder: (_, __) {
          final t = driver.progress;
          if (t <= 0.001) return const SizedBox.shrink();
          return BlockSemantics(
            child: GestureDetector(
              key: const Key('ism-gallery-scrim'),
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: ColoredBox(color: color.withValues(alpha: color.a * t)),
            ),
          );
        },
      );
}
