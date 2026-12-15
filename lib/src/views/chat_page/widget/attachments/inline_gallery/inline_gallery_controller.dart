import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart'
    show AttachmentConfig, IsmChatLog, IsmChatProperties;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart'
    show
        AndroidPermission,
        AssetEntity,
        AssetPathEntity,
        AssetType,
        FilterOptionGroup,
        OrderOption,
        OrderOptionType,
        PermissionRequestOption,
        PermissionState,
        PhotoManager,
        RequestType,
        ThumbnailSize;

/// Photo library access for the inline attachment gallery.
enum IsmChatGalleryAccess {
  /// Not checked yet.
  unknown,

  /// Full access.
  granted,

  /// iOS / Android 14 "selected photos" access.
  limited,

  /// Denied or restricted: the panel shows tiles only.
  denied,
}

/// Device photo library calls used by [IsmChatInlineGallery]. Tests replace
/// it through [IsmChatInlineGallery.debugSetDataSource].
abstract class IsmChatGalleryDataSource {
  /// Current access; asks the user first when [request] is true and the
  /// user has not decided yet.
  Future<IsmChatGalleryAccess> access({required bool request});

  /// Lets the user change the selected photos (limited access).
  Future<void> presentLimited();

  /// "Recent" album (all photos and videos), newest first.
  Future<AssetPathEntity?> recent();

  /// All albums; the "Recent" one first.
  Future<List<AssetPathEntity>> albums();

  Future<int> count(AssetPathEntity album);

  Future<List<AssetEntity>> page(AssetPathEntity album, int page, int size);

  Future<Uint8List?> thumbnail(AssetEntity asset, int size);

  /// A file that can be sent: still images re-encoded as JPEG (max 1920 px),
  /// GIFs and videos as they are. Null when the asset can't be read.
  Future<File?> file(AssetEntity asset);

  void addChangeListener(VoidCallback listener);

  void removeChangeListener(VoidCallback listener);
}

/// [IsmChatGalleryDataSource] over `photo_manager`.
class PhotoManagerGalleryDataSource implements IsmChatGalleryDataSource {
  static const _option = PermissionRequestOption(
    androidPermission: AndroidPermission(
      type: RequestType.common,
      mediaLocation: false,
    ),
  );

  static final _newestFirst = FilterOptionGroup(
    orders: const [OrderOption(type: OrderOptionType.createDate, asc: false)],
  );

  static const _fileTimeout = Duration(seconds: 60);

  @override
  Future<IsmChatGalleryAccess> access({required bool request}) async {
    final state = request
        ? await PhotoManager.requestPermissionExtend(requestOption: _option)
        : await PhotoManager.getPermissionState(requestOption: _option);
    return switch (state) {
      PermissionState.authorized => IsmChatGalleryAccess.granted,
      PermissionState.limited => IsmChatGalleryAccess.limited,
      PermissionState.notDetermined => IsmChatGalleryAccess.unknown,
      PermissionState.denied ||
      PermissionState.restricted =>
        IsmChatGalleryAccess.denied,
    };
  }

  @override
  Future<void> presentLimited() =>
      PhotoManager.presentLimited(type: RequestType.common);

  @override
  Future<AssetPathEntity?> recent() async {
    final paths = await PhotoManager.getAssetPathList(
      onlyAll: true,
      filterOption: _newestFirst,
    );
    return paths.isEmpty ? null : paths.first;
  }

  @override
  Future<List<AssetPathEntity>> albums() => PhotoManager.getAssetPathList(
        filterOption: _newestFirst,
      );

  @override
  Future<int> count(AssetPathEntity album) => album.assetCountAsync;

  @override
  Future<List<AssetEntity>> page(AssetPathEntity album, int page, int size) =>
      album.getAssetListPaged(page: page, size: size);

  @override
  Future<Uint8List?> thumbnail(AssetEntity asset, int size) =>
      asset.thumbnailDataWithSize(ThumbnailSize.square(size), quality: 80);

  @override
  Future<File?> file(AssetEntity asset) async {
    try {
      if (asset.type == AssetType.video) {
        return await asset.file.timeout(_fileTimeout);
      }
      if (_isGif(asset)) return await asset.originFile.timeout(_fileTimeout);
      final source = await asset.file.timeout(_fileTimeout);
      if (source == null) return null;
      return await _compress(source, asset.id) ?? source;
    } catch (e, st) {
      IsmChatLog.error('Inline gallery: could not read ${asset.id}: $e', st);
      return null;
    }
  }

  static bool _isGif(AssetEntity asset) =>
      (asset.mimeType ?? '').toLowerCase().contains('gif') ||
      (asset.title ?? '').toLowerCase().endsWith('.gif');

  /// Same size class as the system picker path (which compresses on pick).
  static Future<File?> _compress(File source, String id) async {
    try {
      final dir = await getTemporaryDirectory();
      final safeId = id.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_');
      final name = p.basenameWithoutExtension(source.path);
      final target = p.join(
        dir.path,
        'ism_gallery_${safeId}_$name.jpg',
      );
      final out = await FlutterImageCompress.compressAndGetFile(
        source.path,
        target,
        quality: 70,
        minWidth: 1920,
        minHeight: 1920,
      );
      return out == null ? null : File(out.path);
    } catch (e) {
      IsmChatLog.error('Inline gallery: compress failed, sending original: $e');
      return null;
    }
  }

  final Map<VoidCallback, ValueChanged<MethodCall>> _listeners = {};

  @override
  void addChangeListener(VoidCallback listener) {
    void callback(MethodCall _) => listener();
    _listeners[listener] = callback;
    PhotoManager.addChangeCallback(callback);
    if (_listeners.length == 1) unawaited(PhotoManager.startChangeNotify());
  }

  @override
  void removeChangeListener(VoidCallback listener) {
    final callback = _listeners.remove(listener);
    if (callback == null) return;
    PhotoManager.removeChangeCallback(callback);
    if (_listeners.isEmpty) unawaited(PhotoManager.stopChangeNotify());
  }
}

/// Assets of one album, loaded in pages as cells ask for them.
class IsmChatGalleryFeed extends ChangeNotifier {
  IsmChatGalleryFeed(this.album, this._source);

  static const int pageSize = 80;

  /// Load the next page this many items before the end of the loaded ones.
  static const int _prefetch = 24;

  final AssetPathEntity album;
  final IsmChatGalleryDataSource _source;

  int _total = 0;
  bool _loaded = false;
  bool _disposed = false;
  int _generation = 0;
  final Map<int, List<AssetEntity>> _pages = {};
  final Set<int> _loading = {};

  /// Number of assets; grid cells beyond the loaded pages show placeholders.
  int get total => _total;

  /// The count has been read at least once.
  bool get isLoaded => _loaded;

  /// Reads the count and the first page.
  Future<void> load() async {
    final generation = ++_generation;
    try {
      final total = await _source.count(album);
      final first = total == 0
          ? const <AssetEntity>[]
          : await _source.page(album, 0, pageSize);
      if (_disposed || generation != _generation) return;
      _total = total;
      _pages
        ..clear()
        ..[0] = first;
      _loading.clear();
      _loaded = true;
      notifyListeners();
    } catch (e, st) {
      IsmChatLog.error('Inline gallery: album load failed: $e', st);
      if (_disposed || generation != _generation) return;
      _loaded = true;
      notifyListeners();
    }
  }

  /// Asset at [index], or null while its page loads (the load starts here).
  AssetEntity? assetAt(int index) {
    final page = index ~/ pageSize;
    final offset = index % pageSize;
    if (offset >= pageSize - _prefetch) _ensurePage(page + 1);
    final items = _pages[page];
    if (items == null) {
      _ensurePage(page);
      return null;
    }
    return offset < items.length ? items[offset] : null;
  }

  void _ensurePage(int page) {
    if (page * pageSize >= _total ||
        _pages.containsKey(page) ||
        _loading.contains(page)) {
      return;
    }
    _loading.add(page);
    final generation = _generation;
    unawaited(
      _source.page(album, page, pageSize).then((items) {
        if (_disposed || generation != _generation) return;
        _loading.remove(page);
        _pages[page] = items;
        notifyListeners();
      }).catchError((Object e) {
        _loading.remove(page);
        IsmChatLog.error('Inline gallery: page $page failed: $e');
      }),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Library state for the inline attachment gallery: access, the "Recent"
/// feed, albums. One per app, so every chat shows the same recents without
/// reloading. Change notifications run only while a panel is open.
class IsmChatInlineGallery extends ChangeNotifier {
  IsmChatInlineGallery._();

  static IsmChatInlineGallery? _instance;

  /// Shared instance.
  static IsmChatInlineGallery get instance =>
      _instance ??= IsmChatInlineGallery._();

  static IsmChatGalleryDataSource? _debugSource;

  /// Replaces the device library (tests). Resets the shared instance.
  @visibleForTesting
  static void debugSetDataSource(IsmChatGalleryDataSource? source) {
    _debugSource = source;
    _instance?.dispose();
    _instance = null;
    _backHandlers.clear();
  }

  static bool? _debugSupported;

  /// Overrides [isSupported] (tests).
  @visibleForTesting
  static void debugSetSupported({bool? supported}) =>
      _debugSupported = supported;

  /// iOS and Android only.
  static bool get isSupported =>
      _debugSupported ??
      (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.iOS ||
              defaultTargetPlatform == TargetPlatform.android));

  /// [AttachmentConfig.showInlineGallery] on a supported platform.
  static bool get isEnabled =>
      isSupported &&
      (IsmChatProperties
              .chatPageProperties.attachmentConfig?.showInlineGallery ??
          false);

  // ------------------------------------------------------------------ back

  static final List<bool Function()> _backHandlers = [];

  /// Registered by an open gallery; returns true when it handled back.
  static void registerBackHandler(bool Function() handler) =>
      _backHandlers.add(handler);

  static void unregisterBackHandler(bool Function() handler) =>
      _backHandlers.remove(handler);

  /// Back press: leaves an album, else collapses an expanded gallery to the
  /// strip. False when no gallery is expanded (the caller closes the panel).
  static bool handleBack() {
    for (final handler in _backHandlers.reversed.toList()) {
      if (handler()) return true;
    }
    return false;
  }

  // ------------------------------------------------------------------ data

  IsmChatGalleryDataSource get source =>
      _source ??= _debugSource ?? PhotoManagerGalleryDataSource();
  IsmChatGalleryDataSource? _source;

  IsmChatGalleryAccess _access = IsmChatGalleryAccess.unknown;
  IsmChatGalleryAccess get access => _access;

  /// Access allows showing photos.
  bool get hasAccess =>
      _access == IsmChatGalleryAccess.granted ||
      _access == IsmChatGalleryAccess.limited;

  /// Checked at least once (a denied result hides the strip).
  bool get accessKnown => _accessChecked;
  bool _accessChecked = false;

  /// Ask at most once per app session.
  bool _requested = false;

  IsmChatGalleryFeed? _recent;

  /// Recent photos and videos; null until access is granted and it loads.
  IsmChatGalleryFeed? get recent => _recent;

  List<AssetPathEntity>? _albums;

  /// Albums; null until [loadAlbums] finishes.
  List<AssetPathEntity>? get albums => _albums;
  bool _albumsStale = true;

  final Map<String, int> _albumCounts = {};
  final Map<String, AssetEntity?> _albumCovers = {};
  final LinkedHashMap<String, IsmChatGalleryFeed> _albumFeeds = LinkedHashMap();

  int _mounted = 0;
  Timer? _changeDebounce;
  Future<void>? _preparing;

  /// A panel showing the gallery mounted: checks access (asking once) and
  /// loads recents. Starts listening for library changes.
  void attach() {
    _mounted++;
    if (_mounted == 1) source.addChangeListener(_onLibraryChanged);
    unawaited(prepare());
  }

  void detach() {
    if (_mounted == 0) return;
    _mounted--;
    if (_mounted == 0) {
      source.removeChangeListener(_onLibraryChanged);
      _changeDebounce?.cancel();
    }
  }

  /// Checks access and loads recents when allowed.
  Future<void> prepare() => _preparing ??= _prepare().whenComplete(() {
        _preparing = null;
      });

  Future<void> _prepare() async {
    try {
      var access = await source.access(request: false);
      if (access == IsmChatGalleryAccess.unknown && !_requested) {
        _requested = true;
        access = await source.access(request: true);
      }
      final changed = access != _access || !_accessChecked;
      _access = access;
      _accessChecked = true;
      if (!hasAccess) {
        _recent?.dispose();
        _recent = null;
        if (changed) notifyListeners();
        return;
      }
      if (_recent == null) {
        final album = await source.recent();
        if (album != null) {
          _recent = IsmChatGalleryFeed(album, source);
          await _recent!.load();
        }
      }
      if (changed || _recent != null) notifyListeners();
    } catch (e, st) {
      IsmChatLog.error('Inline gallery: prepare failed: $e', st);
      _access = IsmChatGalleryAccess.denied;
      _accessChecked = true;
      notifyListeners();
    }
  }

  /// Loads the album list (cached until the library changes).
  Future<void> loadAlbums() async {
    if (!_albumsStale && _albums != null) return;
    _albumsStale = false;
    try {
      final list = await source.albums();
      _albums = list;
      _albumCounts.clear();
      _albumCovers.clear();
      notifyListeners();
    } catch (e, st) {
      IsmChatLog.error('Inline gallery: albums failed: $e', st);
      _albums ??= const [];
      notifyListeners();
    }
  }

  /// Cached item count of [album]; null while it loads (the load starts).
  int? albumCount(AssetPathEntity album) {
    final cached = _albumCounts[album.id];
    if (cached != null) return cached;
    if (!_albumCounts.containsKey(album.id)) {
      _albumCounts[album.id] = -1;
      unawaited(_loadAlbumMeta(album));
    }
    return null;
  }

  /// Newest asset of [album] for its cover; null while it loads.
  AssetEntity? albumCover(AssetPathEntity album) => _albumCovers[album.id];

  Future<void> _loadAlbumMeta(AssetPathEntity album) async {
    try {
      final count = await source.count(album);
      final first =
          count == 0 ? const <AssetEntity>[] : await source.page(album, 0, 1);
      _albumCounts[album.id] = count;
      _albumCovers[album.id] = first.isEmpty ? null : first.first;
      notifyListeners();
    } catch (e) {
      _albumCounts[album.id] = 0;
      IsmChatLog.error('Inline gallery: album info failed: $e');
    }
  }

  /// Feed of [album]; the last three opened albums stay cached.
  IsmChatGalleryFeed feedFor(AssetPathEntity album) {
    if (album.isAll && _recent != null && _recent!.album.id == album.id) {
      return _recent!;
    }
    final cached = _albumFeeds.remove(album.id);
    if (cached != null) {
      _albumFeeds[album.id] = cached;
      return cached;
    }
    final feed = IsmChatGalleryFeed(album, source);
    unawaited(feed.load());
    _albumFeeds[album.id] = feed;
    // Dropped feeds are not disposed: a grid may still listen to one; it is
    // collected once that grid goes away.
    while (_albumFeeds.length > 3) {
      _albumFeeds.remove(_albumFeeds.keys.first);
    }
    return feed;
  }

  /// Opens the system "select more photos" UI (limited access).
  Future<void> manageLimitedAccess() async {
    await source.presentLimited();
    _onLibraryChanged();
  }

  void _onLibraryChanged() {
    _changeDebounce?.cancel();
    _changeDebounce = Timer(const Duration(milliseconds: 300), () {
      _albumsStale = true;
      for (final feed in _albumFeeds.values) {
        unawaited(feed.load());
      }
      final recent = _recent;
      if (recent != null) {
        unawaited(recent.load());
      } else {
        unawaited(prepare());
      }
      if (_albums != null) unawaited(loadAlbums());
    });
  }

  /// Files ready to send for [assets], in order; unreadable ones are left
  /// out.
  Future<List<XFile>> resolveFiles(List<AssetEntity> assets) async {
    final files = await Future.wait(assets.map(source.file));
    return [
      for (final file in files)
        if (file != null) XFile(file.path),
    ];
  }

  @override
  void dispose() {
    _changeDebounce?.cancel();
    if (_mounted > 0) source.removeChangeListener(_onLibraryChanged);
    _recent?.dispose();
    for (final feed in _albumFeeds.values) {
      feed.dispose();
    }
    super.dispose();
  }
}

/// Square thumbnail of a library asset, cached by Flutter's image cache.
@immutable
class IsmChatGalleryThumbnail extends ImageProvider<IsmChatGalleryThumbnail> {
  const IsmChatGalleryThumbnail(this.asset, this.size, this.source);

  final AssetEntity asset;

  /// Edge in physical pixels.
  final int size;

  final IsmChatGalleryDataSource source;

  @override
  Future<IsmChatGalleryThumbnail> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    IsmChatGalleryThumbnail key,
    ImageDecoderCallback decode,
  ) =>
      MultiFrameImageStreamCompleter(
        codec: _load(decode),
        scale: 1,
        debugLabel: 'IsmChatGalleryThumbnail(${asset.id})',
      );

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await source.thumbnail(asset, size);
    if (bytes == null || bytes.isEmpty) {
      throw StateError('No thumbnail for ${asset.id}');
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is IsmChatGalleryThumbnail &&
      other.asset.id == asset.id &&
      other.asset.modifiedDateSecond == asset.modifiedDateSecond &&
      other.size == size;

  @override
  int get hashCode => Object.hash(asset.id, asset.modifiedDateSecond, size);
}
