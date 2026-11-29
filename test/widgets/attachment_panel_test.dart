import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/test_bootstrap.dart';

/// WhatsApp-style keyboard-height panel: [IsmChatComposerPanelSlot] keeps the
/// composer still while the keyboard, emoji board and attachment panel swap,
/// and [IsmChatAttachmentBoard] renders the tiles.
void main() {
  group('IsmChatComposerPanelSlot', () {
    setUp(() {
      configureChatSdk();
      IsmChatUtility.resetComposerKeyboardMetricsForTest();
    });
    tearDown(() async {
      IsmChatUtility.resetComposerKeyboardMetricsForTest();
      await resetChatSdk();
    });

    const screenHeight = 800.0;
    const homeIndicator = 34.0;
    const keyboard = 340.0;
    const composerKey = Key('composer');
    const emojiKey = Key('emoji-board');
    const attachKey = Key('attachment-board');

    late ValueNotifier<bool> emoji;
    late ValueNotifier<bool> attach;
    late FocusNode focus;

    /// iOS-like metrics: padding shrinks as the keyboard covers the
    /// home indicator.
    void setKeyboard(WidgetTester tester, double inset) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      tester.view.padding =
          FakeViewPadding(bottom: math.max(homeIndicator - inset, 0));
    }

    double composerBottom(WidgetTester tester) =>
        tester.getBottomLeft(find.byKey(composerKey)).dy;

    Future<void> pumpHarness(WidgetTester tester) async {
      emoji = ValueNotifier(false);
      attach = ValueNotifier(false);
      focus = FocusNode();
      addTearDown(() {
        emoji.dispose();
        attach.dispose();
        focus.dispose();
      });
      await pumpChatHost(
        tester,
        child: Column(
          children: [
            const Expanded(child: SizedBox.expand()),
            Focus(focusNode: focus, child: const SizedBox.shrink()),
            AnimatedBuilder(
              animation: Listenable.merge([emoji, attach]),
              builder: (_, __) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SafeArea(
                    top: false,
                    bottom: !(emoji.value || attach.value),
                    child: const SizedBox(
                      key: composerKey,
                      height: 50,
                      width: double.infinity,
                    ),
                  ),
                  IsmChatComposerPanelSlot(
                    showEmoji: emoji.value,
                    showAttachments: attach.value,
                    focusNode: focus,
                    emojiBoard: const SizedBox(key: emojiKey),
                    attachmentBoard: const SizedBox(key: attachKey),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
      tester.view.viewPadding = const FakeViewPadding(bottom: homeIndicator);
      setKeyboard(tester, 0);
      await tester.pump();
    }

    /// Shows the keyboard and lets the slot record its settled height.
    Future<void> showKeyboard(WidgetTester tester) async {
      focus.requestFocus();
      setKeyboard(tester, keyboard);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    }

    testWidgets('composer rests above the home indicator with no panel',
        (tester) async {
      await pumpHarness(tester);
      expect(composerBottom(tester), screenHeight - homeIndicator);
      expect(find.byKey(attachKey), findsNothing);
      expect(find.byKey(emojiKey), findsNothing);
    });

    testWidgets('keyboard -> attachments keeps the composer still',
        (tester) async {
      await pumpHarness(tester);
      await showKeyboard(tester);
      const restingBottom = screenHeight - keyboard;
      expect(composerBottom(tester), restingBottom);

      // Panel opens and the keyboard slides down underneath it.
      focus.unfocus();
      attach.value = true;
      await tester.pump();
      expect(find.byKey(attachKey), findsOneWidget);
      for (final inset in [keyboard, 250.0, 120.0, 20.0, 0.0]) {
        setKeyboard(tester, inset);
        await tester.pump();
        expect(composerBottom(tester), closeTo(restingBottom, 0.01),
            reason: 'inset $inset');
      }
      await tester.pump(const Duration(milliseconds: 200));
    });

    testWidgets('attachments -> keyboard hands off without a jump',
        (tester) async {
      await pumpHarness(tester);
      await showKeyboard(tester);
      focus.unfocus();
      attach.value = true;
      await tester.pump();
      setKeyboard(tester, 0);
      await tester.pump();
      const restingBottom = screenHeight - keyboard;
      expect(composerBottom(tester), closeTo(restingBottom, 0.01));

      // Keyboard icon: focus the field and close the panel.
      focus.requestFocus();
      attach.value = false;
      await tester.pump();
      expect(composerBottom(tester), closeTo(restingBottom, 0.01));
      expect(find.byKey(attachKey), findsOneWidget,
          reason: 'panel stays until the keyboard is up');

      for (final inset in [20.0, 170.0, keyboard]) {
        setKeyboard(tester, inset);
        await tester.pump();
        expect(composerBottom(tester), closeTo(restingBottom, 0.01),
            reason: 'inset $inset');
      }
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(attachKey), findsNothing);
      expect(composerBottom(tester), closeTo(restingBottom, 0.01));
    });

    testWidgets('handoff collapses when no soft keyboard appears',
        (tester) async {
      await pumpHarness(tester);
      await showKeyboard(tester);
      focus.unfocus();
      setKeyboard(tester, 0);
      await tester.pump(const Duration(milliseconds: 200));

      attach.value = true;
      await tester.pumpAndSettle();
      focus.requestFocus();
      attach.value = false;
      await tester.pump();
      expect(find.byKey(attachKey), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(find.byKey(attachKey), findsNothing);
      expect(composerBottom(tester), screenHeight - homeIndicator);
    });

    testWidgets('opens and closes with a slide when no keyboard is involved',
        (tester) async {
      await pumpHarness(tester);
      await showKeyboard(tester);
      focus.unfocus();
      setKeyboard(tester, 0);
      await tester.pump(const Duration(milliseconds: 200));
      const restingBottom = screenHeight - homeIndicator;
      expect(composerBottom(tester), restingBottom);

      attach.value = true;
      await tester.pump();
      // First frame continues from the resting position.
      expect(composerBottom(tester), closeTo(restingBottom, 0.01));
      await tester.pumpAndSettle();
      expect(composerBottom(tester), closeTo(screenHeight - keyboard, 0.01));

      attach.value = false;
      await tester.pump();
      expect(composerBottom(tester), closeTo(screenHeight - keyboard, 0.01));
      await tester.pumpAndSettle();
      expect(composerBottom(tester), closeTo(restingBottom, 0.01));
      expect(find.byKey(attachKey), findsNothing);
    });

    testWidgets('emoji <-> attachments swap at the same height',
        (tester) async {
      await pumpHarness(tester);
      await showKeyboard(tester);
      focus.unfocus();
      attach.value = true;
      await tester.pump();
      setKeyboard(tester, 0);
      await tester.pump(const Duration(milliseconds: 200));
      final openBottom = composerBottom(tester);

      attach.value = false;
      emoji.value = true;
      await tester.pump();
      expect(find.byKey(emojiKey), findsOneWidget);
      expect(find.byKey(attachKey), findsNothing);
      expect(composerBottom(tester), closeTo(openBottom, 0.01));

      emoji.value = false;
      attach.value = true;
      await tester.pump();
      expect(find.byKey(attachKey), findsOneWidget);
      expect(find.byKey(emojiKey), findsNothing);
      expect(composerBottom(tester), closeTo(openBottom, 0.01));
      await tester.pumpAndSettle();
    });

    testWidgets('records the settled keyboard height', (tester) async {
      await pumpHarness(tester);
      await showKeyboard(tester);
      final context = tester.element(find.byKey(composerKey));
      expect(IsmChatUtility.composerPanelHeight(context), keyboard);
    });
  });

  group('IsmChatAttachmentBoard', () {
    Future<List<IsmChatAttachmentType>> pushBoard(
      WidgetTester tester, {
      double height = 340,
    }) async {
      final selected = <IsmChatAttachmentType>[];
      // Push without awaiting: the route only completes when popped.
      // ignore: unawaited_futures
      IsmChatConfig.kNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                height: height,
                child: IsmChatAttachmentBoard(onSelected: selected.add),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return selected;
    }

    Offset tileCenter(WidgetTester tester, IsmChatAttachmentType type) =>
        tester.getCenter(find.byKey(Key('ism-attachment-tile-${type.name}')));

    chatTestWidgets('shows built-in tiles in WhatsApp order, 4 per row',
        (tester, ctx) async {
      final selected = await pushBoard(tester);
      final gallery = tileCenter(tester, IsmChatAttachmentType.gallery);
      final camera = tileCenter(tester, IsmChatAttachmentType.camera);
      final location = tileCenter(tester, IsmChatAttachmentType.location);
      final contact = tileCenter(tester, IsmChatAttachmentType.contact);
      final document = tileCenter(tester, IsmChatAttachmentType.document);

      // First row: Photos, Camera, Location, Contact.
      for (final tile in [camera, location, contact]) {
        expect(tile.dy, gallery.dy);
      }
      expect(gallery.dx < camera.dx, isTrue);
      expect(camera.dx < location.dx, isTrue);
      expect(location.dx < contact.dx, isTrue);
      // Second row: Document.
      expect(document.dy > gallery.dy, isTrue);
      expect(document.dx, gallery.dx);
      expect(find.text(IsmChatStrings.photos), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('ism-attachment-tile-camera')),
      );
      expect(selected, [IsmChatAttachmentType.camera]);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('respects the allowed attachment types',
        (tester, ctx) async {
      IsmChatProperties.chatPageProperties = IsmChatPageProperties(
        attachments: const [
          IsmChatAttachmentType.document,
          IsmChatAttachmentType.gallery,
        ],
      );
      await pushBoard(tester);
      expect(
        find.byKey(const Key('ism-attachment-tile-gallery')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('ism-attachment-tile-document')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('ism-attachment-tile-camera')),
        findsNothing,
      );
      // Display order follows the SDK list, not the allow-list order.
      expect(
        tileCenter(tester, IsmChatAttachmentType.gallery).dx <
            tileCenter(tester, IsmChatAttachmentType.document).dx,
        isTrue,
      );
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('scrolls when the panel is shorter than its tiles',
        (tester, ctx) async {
      await pushBoard(tester, height: 160);
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(IsmChatAttachmentBoard),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollable.position.maxScrollExtent, greaterThan(0));
    }, setUpApi: (api) => api.registerSendDefaults());
  });

  group('IsmChatAttachmentCardTheme', () {
    setUp(configureChatSdk);
    tearDown(resetChatSdk);

    testWidgets('a partial host theme keeps SDK tile and icon colors',
        (tester) async {
      await pumpChatHost(tester);
      final context = IsmChatConfig.kNavigatorKey.currentContext!;
      final resolved = IsmChatThemeResolver.attachmentCard(
        context,
        mode: Brightness.light,
        custom: const IsmChatAttachmentCardTheme(
          backgroundColor: Colors.red,
          labelTextStyle: TextStyle(fontSize: 12),
          iconColors: {IsmChatAttachmentType.camera: Colors.green},
        ),
      );
      final defaults = IsmChatAttachmentCardTheme.light();
      expect(resolved.backgroundColor, Colors.red);
      expect(resolved.tileColor, defaults.tileColor);
      expect(resolved.borderColor, defaults.borderColor);
      expect(resolved.iconColors?[IsmChatAttachmentType.camera], Colors.green);
      expect(
        resolved.iconColors?[IsmChatAttachmentType.gallery],
        defaults.iconColors?[IsmChatAttachmentType.gallery],
      );
    });
  });

  group('IsmChatPageController panels', () {
    chatTestWidgets('attachment and emoji panels are mutually exclusive',
        (tester, ctx) async {
      final page = ctx.page;
      expect(page.isComposerPanelOpen, isFalse);

      page.toggleAttachmentBoard(true);
      expect(page.showAttachmentBoard, isTrue);
      expect(page.showEmojiBoard, isFalse);

      page.toggleEmojiBoard();
      expect(page.showEmojiBoard, isTrue);
      expect(page.showAttachmentBoard, isFalse);

      page.toggleAttachmentBoard();
      expect(page.showAttachmentBoard, isTrue);
      expect(page.showEmojiBoard, isFalse);

      page.toggleAttachmentBoard(false, false);
      expect(page.isComposerPanelOpen, isFalse);

      page
        ..toggleAttachmentBoard(true)
        ..closeComposerPanels();
      expect(page.isComposerPanelOpen, isFalse);
    }, setUpApi: (api) => api.registerSendDefaults());
  });
}
