import 'dart:io';

import 'package:camera/camera.dart' show XFile;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/res/l10n/chat_locale_en.dart';
import 'package:isometrik_chat_flutter/src/res/l10n/chat_locale_fr.dart';
import 'package:isometrik_chat_flutter/src/res/l10n/chat_locale_pt.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/gallery_grid.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/gallery_sheet_scroll.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/attachments/inline_gallery/inline_gallery_controller.dart';
import 'package:photo_manager/photo_manager.dart'
    show AssetEntity, AssetPathEntity;

import '../helpers/test_bootstrap.dart';

/// Photo library stand-in: 30 recent items (every 5th a video) and one
/// extra album.
class _FakeGallerySource implements IsmChatGalleryDataSource {
  IsmChatGalleryAccess result = IsmChatGalleryAccess.granted;
  int requests = 0;

  final recentAlbum = AssetPathEntity(id: 'all', name: 'Recents', isAll: true);
  final cameraAlbum = AssetPathEntity(id: 'cam', name: 'Camera Roll');

  final List<AssetEntity> assets = List.generate(
    30,
    (i) => AssetEntity(
      id: 'a$i',
      typeInt: i % 5 == 0 ? 2 : 1,
      width: 100,
      height: 100,
      duration: i % 5 == 0 ? 75 : 0,
    ),
  );

  @override
  Future<IsmChatGalleryAccess> access({required bool request}) async {
    // Undecided until asked once.
    if (!request && requests == 0) return IsmChatGalleryAccess.unknown;
    if (request) requests++;
    return result;
  }

  @override
  Future<void> presentLimited() async {}

  @override
  Future<AssetPathEntity?> recent() async => recentAlbum;

  @override
  Future<List<AssetPathEntity>> albums() async => [recentAlbum, cameraAlbum];

  @override
  Future<int> count(AssetPathEntity album) async =>
      album.id == 'all' ? assets.length : 3;

  @override
  Future<List<AssetEntity>> page(
    AssetPathEntity album,
    int page,
    int size,
  ) async {
    final all = album.id == 'all' ? assets : assets.sublist(0, 3);
    final start = page * size;
    if (start >= all.length) return const [];
    return all.sublist(start, (start + size).clamp(0, all.length));
  }

  @override
  Future<Uint8List?> thumbnail(AssetEntity asset, int size) async => null;

  @override
  Future<File?> file(AssetEntity asset) async =>
      File('/tmp/ism_gallery_${asset.id}.jpg');

  @override
  void addChangeListener(VoidCallback listener) {}

  @override
  void removeChangeListener(VoidCallback listener) {}
}

void main() {
  group('resolveGallerySnap', () {
    test('slow drags need a quarter of the travel to open', () {
      expect(
        resolveGallerySnap(
          extent: 20,
          maxExtent: 100,
          velocity: 0,
          startedOpen: false,
        ),
        isFalse,
      );
      expect(
        resolveGallerySnap(
          extent: 30,
          maxExtent: 100,
          velocity: 0,
          startedOpen: false,
        ),
        isTrue,
      );
    });

    test('an open sheet closes below three quarters', () {
      expect(
        resolveGallerySnap(
          extent: 80,
          maxExtent: 100,
          velocity: 0,
          startedOpen: true,
        ),
        isTrue,
      );
      expect(
        resolveGallerySnap(
          extent: 70,
          maxExtent: 100,
          velocity: 0,
          startedOpen: true,
        ),
        isFalse,
      );
    });

    test('a fling follows its direction', () {
      expect(
        resolveGallerySnap(
          extent: 5,
          maxExtent: 100,
          velocity: -900,
          startedOpen: false,
        ),
        isTrue,
      );
      expect(
        resolveGallerySnap(
          extent: 95,
          maxExtent: 100,
          velocity: 900,
          startedOpen: true,
        ),
        isFalse,
      );
    });

    test('no gallery never opens', () {
      expect(
        resolveGallerySnap(
          extent: 50,
          maxExtent: 0,
          velocity: -900,
          startedOpen: false,
        ),
        isFalse,
      );
    });
  });

  test('gallery strings exist in every locale', () {
    const keys = [
      'albums',
      'galleryManageAccess',
      'galleryLimitedAccess',
      'gallerySelectedCount',
      'galleryAlbumItems',
      'galleryEmpty',
      'galleryClose',
      'galleryBack',
      'gallerySend',
      'gallerySelect',
    ];
    for (final locale in [
      kIsmChatLocaleEn,
      kIsmChatLocaleFr,
      kIsmChatLocalePt
    ]) {
      for (final key in keys) {
        expect(locale[key], isNotNull, reason: key);
      }
    }
  });

  group('inline attachment gallery', () {
    late _FakeGallerySource source;
    late ValueNotifier<bool> attach;
    late List<List<XFile>> picked;
    late List<IsmChatAttachmentType> tiles;

    const keyboard = 340.0;

    setUp(() {
      source = _FakeGallerySource();
      IsmChatInlineGallery.debugSetDataSource(source);
      IsmChatInlineGallery.debugSetSupported(supported: true);
      IsmChatUtility.resetComposerKeyboardMetricsForTest();
      IsmChatUtility.recordSettledKeyboardInset(keyboard);
    });

    tearDown(() {
      IsmChatInlineGallery.debugSetDataSource(null);
      IsmChatInlineGallery.debugSetSupported();
      IsmChatUtility.resetComposerKeyboardMetricsForTest();
    });

    void enableGallery({bool enabled = true}) {
      IsmChatProperties.chatPageProperties = IsmChatPageProperties(
        attachmentConfig: AttachmentConfig(showInlineGallery: enabled),
      );
    }

    /// Composer + slot, like the chat page; closing the panel clears
    /// [attach].
    Future<void> pumpPanel(WidgetTester tester) async {
      attach = ValueNotifier(true);
      picked = [];
      tiles = [];
      final focus = FocusNode();
      addTearDown(() {
        attach.dispose();
        focus.dispose();
      });
      // ignore: unawaited_futures
      IsmChatConfig.kNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            resizeToAvoidBottomInset: false,
            body: ValueListenableBuilder<bool>(
              valueListenable: attach,
              builder: (_, open, __) => IsmChatComposerPanelLayout(
                showEmoji: false,
                showAttachments: open,
                focusNode: focus,
                emojiBoard: const SizedBox(),
                attachmentBoard: IsmChatAttachmentBoard(
                  onSelected: tiles.add,
                  onAssetsPicked: picked.add,
                  onClose: () => attach.value = false,
                ),
                child: const Column(
                  children: [
                    Expanded(child: SizedBox.expand()),
                    SizedBox(height: 50, width: double.infinity),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder thumb(int i) => find.byKey(ValueKey('a$i'));

    Future<void> openSheet(WidgetTester tester) async {
      await tester.drag(thumb(0), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ism-gallery-scrim')), findsOneWidget);
    }

    chatTestWidgets('recent photos peek under the tiles', (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      expect(source.requests, 1, reason: 'asks for access once');
      expect(thumb(0), findsOneWidget);
      final tile = tester.getRect(
        find.byKey(const Key('ism-attachment-tile-document')),
      );
      final first = tester.getRect(thumb(0));
      expect(first.top, greaterThan(tile.bottom));
      expect(first.top, lessThan(800));
      expect(find.byKey(const Key('ism-gallery-scrim')), findsNothing);

      // Tiles still work.
      await tester.tap(find.byKey(const Key('ism-attachment-tile-camera')));
      expect(tiles, [IsmChatAttachmentType.camera]);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('no strip when access is denied', (tester, ctx) async {
      source.result = IsmChatGalleryAccess.denied;
      enableGallery();
      await pumpPanel(tester);
      expect(find.byType(IsmGalleryGrid), findsNothing);
      expect(
        find.byKey(const Key('ism-attachment-tile-gallery')),
        findsOneWidget,
      );
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('no strip with the flag off', (tester, ctx) async {
      enableGallery(enabled: false);
      await pumpPanel(tester);
      expect(find.byType(IsmGalleryGrid), findsNothing);
      expect(source.requests, 0);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('no gallery on desktop', (tester, ctx) async {
      IsmChatInlineGallery.debugSetSupported();
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        enableGallery();
        await pumpPanel(tester);
        expect(find.byType(IsmGalleryGrid), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('dragging the strip up opens the gallery; X collapses it',
        (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      final stripTop = tester.getTopLeft(thumb(0)).dy;
      await openSheet(tester);
      expect(tester.getTopLeft(thumb(0)).dy, lessThan(stripTop - 300));
      expect(find.byKey(const Key('ism-gallery-close')).hitTestable(),
          findsOneWidget);

      await tester.tap(find.byKey(const Key('ism-gallery-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ism-gallery-scrim')), findsNothing);
      expect(tester.getTopLeft(thumb(0)).dy, closeTo(stripTop, 0.5));
      expect(attach.value, isTrue, reason: 'panel stays open');
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('a scrim tap collapses to the panel', (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      await openSheet(tester);
      await tester.tapAt(const Offset(200, 2));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ism-gallery-scrim')), findsNothing);
      expect(attach.value, isTrue);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('back collapses first, then reports nothing to handle',
        (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      expect(IsmChatInlineGallery.handleBack(), isFalse);
      await openSheet(tester);
      expect(IsmChatInlineGallery.handleBack(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ism-gallery-scrim')), findsNothing);
      expect(IsmChatInlineGallery.handleBack(), isFalse);
      expect(attach.value, isTrue);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('dragging an open gallery down stops at the strip',
        (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      final stripTop = tester.getTopLeft(thumb(0)).dy;
      await openSheet(tester);
      await tester.drag(thumb(0), const Offset(0, 900));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ism-gallery-scrim')), findsNothing);
      expect(tester.getTopLeft(thumb(0)).dy, closeTo(stripTop, 0.5));
      expect(attach.value, isTrue);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('dragging the panel down from the strip closes it',
        (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      await tester.drag(
        find.byKey(const Key('ism-attachment-handle')),
        const Offset(0, 200),
      );
      await tester.pumpAndSettle();
      expect(attach.value, isFalse);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('a short drag down springs the panel back',
        (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      final handle = find.byKey(const Key('ism-attachment-handle'));
      final top = tester.getTopLeft(handle).dy;
      await tester.timedDrag(
        handle,
        const Offset(0, 40),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();
      expect(attach.value, isTrue);
      expect(tester.getTopLeft(handle).dy, closeTo(top, 0.5));
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('selection is numbered and capped', (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      await openSheet(tester);
      await tester.longPress(thumb(1));
      await tester.pump();
      await tester.tap(thumb(3));
      await tester.pump();
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text(IsmChatStrings.gallerySelectedCount(2)), findsOneWidget);

      // A tap while selecting toggles.
      await tester.tap(thumb(1));
      await tester.pump();
      expect(find.text('2'), findsNothing);
      expect(find.text('1'), findsOneWidget);

      final max = IsmChatConstants.maxOutboundPickerAttachments;
      for (var i = 4; find.text('$max').evaluate().isEmpty; i++) {
        await tester.tap(thumb(i));
        await tester.pump();
      }
      await tester.tap(thumb(12));
      await tester.pump();
      expect(find.text('${max + 1}'), findsNothing);
      expect(
          find.text(IsmChatStrings.gallerySelectedCount(max)), findsOneWidget);
      await tester.pumpAndSettle();
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('send hands over the files and closes the panel',
        (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      await openSheet(tester);
      await tester.longPress(thumb(2));
      await tester.pump();
      await tester.tap(thumb(1));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ism-gallery-send')));
      await tester.pump();
      expect(picked, hasLength(1));
      expect(
        picked.single.map((f) => f.path),
        ['/tmp/ism_gallery_a2.jpg', '/tmp/ism_gallery_a1.jpg'],
      );
      // No real preview route here: the reset falls back to a timer.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(attach.value, isFalse);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('taps from the strip select several, then send',
        (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      await tester.tap(thumb(0));
      await tester.pumpAndSettle();
      expect(picked, isEmpty, reason: 'a tap selects, it does not send');
      expect(find.byKey(const Key('ism-gallery-scrim')), findsOneWidget);
      expect(find.byKey(const Key('ism-gallery-send')).hitTestable(),
          findsOneWidget);

      await tester.tap(thumb(2));
      await tester.pumpAndSettle();
      expect(find.text(IsmChatStrings.gallerySelectedCount(2)), findsOneWidget);
      await tester.tap(find.byKey(const Key('ism-gallery-send')));
      await tester.pump();
      expect(
        picked.single.map((f) => f.path),
        ['/tmp/ism_gallery_a0.jpg', '/tmp/ism_gallery_a2.jpg'],
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(attach.value, isFalse);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('deselecting at the strip keeps it collapsed',
        (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      await tester.tap(thumb(0));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ism-gallery-close')));
      await tester.pumpAndSettle();
      await tester.tap(thumb(0));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ism-gallery-scrim')), findsNothing);
      expect(find.text('1'), findsNothing);
      expect(picked, isEmpty);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('albums: list, album, back', (tester, ctx) async {
      enableGallery();
      await pumpPanel(tester);
      await openSheet(tester);
      await tester.tap(find.byKey(const Key('ism-gallery-tab-albums')));
      await tester.pumpAndSettle();
      expect(find.text('Camera Roll'), findsOneWidget);
      expect(find.text(IsmChatStrings.galleryAlbumItems(3)), findsOneWidget);

      await tester.tap(find.text('Camera Roll'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ism-gallery-back')), findsOneWidget);
      expect(thumb(2), findsOneWidget);
      expect(thumb(3), findsNothing);

      // Back leaves the album, then collapses.
      expect(IsmChatInlineGallery.handleBack(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Camera Roll'), findsOneWidget);
      expect(find.byKey(const Key('ism-gallery-close')), findsOneWidget);
    }, setUpApi: (api) => api.registerSendDefaults());
  });

  group('composer slot drag handle', () {
    setUp(() {
      configureChatSdk();
      IsmChatUtility.resetComposerKeyboardMetricsForTest();
    });
    tearDown(() async {
      IsmChatUtility.resetComposerKeyboardMetricsForTest();
      await resetChatSdk();
    });

    testWidgets('options-only panel closes with a drag down', (tester) async {
      final attach = ValueNotifier(true);
      final focus = FocusNode();
      addTearDown(() {
        attach.dispose();
        focus.dispose();
      });
      await pumpChatHost(
        tester,
        child: ValueListenableBuilder<bool>(
          valueListenable: attach,
          builder: (_, open, __) => IsmChatComposerPanelLayout(
            showEmoji: false,
            showAttachments: open,
            focusNode: focus,
            emojiBoard: const SizedBox(),
            attachmentBoard: IsmChatAttachmentBoard(
              onSelected: (_) {},
              onClose: () => attach.value = false,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final handle = find.byKey(const Key('ism-attachment-handle'));
      expect(handle, findsOneWidget);
      await tester.drag(handle, const Offset(0, 220));
      await tester.pumpAndSettle();
      expect(attach.value, isFalse);
      expect(handle, findsNothing);
    });
  });
}
