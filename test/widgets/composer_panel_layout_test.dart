import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/test_bootstrap.dart';

/// [IsmChatComposerPanelLayout]: keyboard, emoji board and attachment panel
/// share one area in a non-resizing Scaffold, and swaps never move the
/// composer. The slot inside a *resizing* Scaffold is covered by
/// `attachment_panel_test.dart`.
void main() {
  const screenHeight = 800.0;
  const homeIndicator = 34.0;
  const keyboard = 340.0;
  const composerKey = Key('composer');
  const emojiKey = Key('emoji-board');
  const attachKey = Key('attachment-board');
  const searchKey = Key('emoji-search');

  late ValueNotifier<bool> emoji;
  late ValueNotifier<bool> attach;
  late FocusNode focus;
  late int contentBuilds;
  MediaQueryData? composerMedia;

  setUp(() {
    configureChatSdk();
    IsmChatUtility.resetComposerKeyboardMetricsForTest();
    contentBuilds = 0;
    composerMedia = null;
  });
  tearDown(() async {
    IsmChatUtility.resetComposerKeyboardMetricsForTest();
    await resetChatSdk();
  });

  /// iOS-like metrics: padding shrinks as the keyboard covers the home
  /// indicator; viewPadding does not.
  void setKeyboard(WidgetTester tester, double inset) {
    tester.view.viewInsets = FakeViewPadding(bottom: inset);
    tester.view.padding =
        FakeViewPadding(bottom: math.max(homeIndicator - inset, 0));
  }

  double composerBottom(WidgetTester tester) =>
      tester.getBottomLeft(find.byKey(composerKey)).dy;

  Future<void> pumpLayout(
    WidgetTester tester, {
    bool resizingHost = false,
    Size size = const Size(400, screenHeight),
  }) async {
    emoji = ValueNotifier(false);
    attach = ValueNotifier(false);
    focus = FocusNode();
    addTearDown(() {
      emoji.dispose();
      attach.dispose();
      focus.dispose();
    });
    await pumpChatHost(tester, size: size);
    tester.view.viewPadding = const FakeViewPadding(bottom: homeIndicator);
    setKeyboard(tester, 0);

    final content = Column(
      children: [
        Expanded(
          child: Builder(
            builder: (context) {
              contentBuilds++;
              return const SizedBox.expand();
            },
          ),
        ),
        Focus(focusNode: focus, child: const SizedBox.shrink()),
        // A host composer: only a SafeArea, no knowledge of the panels.
        Builder(
          builder: (context) {
            composerMedia = MediaQuery.of(context);
            return const SafeArea(
              top: false,
              child: SizedBox(
                key: composerKey,
                height: 50,
                width: double.infinity,
              ),
            );
          },
        ),
      ],
    );
    Widget page = Scaffold(
      resizeToAvoidBottomInset: false,
      body: AnimatedBuilder(
        animation: Listenable.merge([emoji, attach]),
        builder: (_, __) => IsmChatComposerPanelLayout(
          showEmoji: emoji.value,
          showAttachments: attach.value,
          focusNode: focus,
          emojiBoard: const Align(
            key: emojiKey,
            alignment: Alignment.topCenter,
            child: Material(child: TextField(key: searchKey)),
          ),
          attachmentBoard: const SizedBox(key: attachKey),
          child: content,
        ),
      ),
    );
    if (resizingHost) page = Scaffold(body: page);
    // ignore: unawaited_futures
    IsmChatConfig.kNavigatorKey.currentState!.push(
      PageRouteBuilder<void>(pageBuilder: (_, __, ___) => page),
    );
    await tester.pumpAndSettle();
  }

  /// Shows the keyboard and lets the slot record its settled height.
  Future<void> showKeyboard(
    WidgetTester tester, [
    double height = keyboard,
  ]) async {
    focus.requestFocus();
    setKeyboard(tester, height);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  Future<void> openAttachmentsOverKeyboard(WidgetTester tester) async {
    await showKeyboard(tester);
    attach.value = true;
    await tester.pump();
    focus.unfocus();
    setKeyboard(tester, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('without a panel it matches a resizing Scaffold', (tester) async {
    await pumpLayout(tester);
    for (final inset in [0.0, 20.0, 34.0, 120.0, keyboard]) {
      setKeyboard(tester, inset);
      await tester.pump();
      expect(
        composerBottom(tester),
        screenHeight - math.max(inset, inset + math.max(34 - inset, 0)),
        reason: 'inset $inset',
      );
      expect(composerMedia!.viewInsets.bottom, 0);
      expect(composerMedia!.padding.bottom, math.max(34 - inset, 0));
      expect(composerMedia!.viewPadding.bottom, math.max(34 - inset, 0));
    }
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('a resizing host Scaffold does not lift the composer twice',
      (tester) async {
    await pumpLayout(tester, resizingHost: true);
    await showKeyboard(tester);
    expect(composerBottom(tester), screenHeight - keyboard);
    attach.value = true;
    await tester.pump();
    expect(composerBottom(tester), closeTo(screenHeight - keyboard, 0.01));
    focus.unfocus();
    setKeyboard(tester, 0);
    await tester.pump();
    expect(composerBottom(tester), closeTo(screenHeight - keyboard, 0.01));
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('the panel is at full height behind the keyboard before it hides',
      (tester) async {
    await pumpLayout(tester);
    await showKeyboard(tester);
    attach.value = true;
    await tester.pump();

    final panel = tester.getRect(find.byKey(attachKey));
    expect(panel.top, closeTo(composerBottom(tester), 0.01));
    expect(panel.bottom, closeTo(screenHeight, 0.01));
    expect(panel.height, closeTo(keyboard, 0.01));

    // The area that clips the panel is just as tall, so it really paints.
    final clip = tester.getRect(
      find.ancestor(of: find.byKey(attachKey), matching: find.byType(ClipRect)),
    );
    expect(clip, panel);
    await tester.pumpAndSettle();
  });

  for (final (name, insets) in [
    ('one frame', [0.0]),
    ('a slide', [250.0, 120.0, 20.0, 0.0]),
  ]) {
    testWidgets('keyboard -> panel in $name keeps the composer still',
        (tester) async {
      await pumpLayout(tester);
      await showKeyboard(tester);
      attach.value = true;
      await tester.pump();
      focus.unfocus();
      for (final inset in insets) {
        setKeyboard(tester, inset);
        await tester.pump();
        expect(
          composerBottom(tester),
          closeTo(screenHeight - keyboard, 0.01),
          reason: 'inset $inset',
        );
      }
      await tester.pump(const Duration(milliseconds: 200));
    });

    testWidgets('panel -> keyboard in $name keeps composer and panel still',
        (tester) async {
      await pumpLayout(tester);
      await openAttachmentsOverKeyboard(tester);
      final panelTop = tester.getTopLeft(find.byKey(attachKey)).dy;

      focus.requestFocus();
      attach.value = false;
      await tester.pump();
      // Before the keyboard shows: nothing may move, not even by the home
      // indicator.
      expect(
        composerBottom(tester),
        closeTo(screenHeight - keyboard, 0.01),
      );
      expect(tester.getTopLeft(find.byKey(attachKey)).dy, panelTop);

      for (final inset in [...insets.reversed.skip(1), keyboard]) {
        setKeyboard(tester, inset);
        await tester.pump();
        expect(
          composerBottom(tester),
          closeTo(screenHeight - keyboard, 0.01),
          reason: 'inset $inset',
        );
        expect(tester.getTopLeft(find.byKey(attachKey)).dy, panelTop);
      }
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(attachKey), findsNothing);
      expect(composerBottom(tester), closeTo(screenHeight - keyboard, 0.01));
    });
  }

  testWidgets('opening while the keyboard is still rising does not jump',
      (tester) async {
    await pumpLayout(tester);
    await showKeyboard(tester);
    focus.unfocus();
    setKeyboard(tester, 0);
    await tester.pump(const Duration(milliseconds: 200));

    focus.requestFocus();
    setKeyboard(tester, 200);
    await tester.pump();
    attach.value = true;
    await tester.pump();
    expect(composerBottom(tester), closeTo(screenHeight - 200, 1));

    // The keyboard goes away in one frame; the panel keeps gliding up.
    focus.unfocus();
    setKeyboard(tester, 0);
    var previous = composerBottom(tester);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final bottom = composerBottom(tester);
      expect(bottom, lessThanOrEqualTo(previous + 0.01));
      previous = bottom;
    }
    expect(previous, closeTo(screenHeight - keyboard, 0.01));
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('a shorter keyboard: the composer glides down to it',
      (tester) async {
    await pumpLayout(tester);
    await openAttachmentsOverKeyboard(tester);

    focus.requestFocus();
    attach.value = false;
    await tester.pump();
    setKeyboard(tester, 260);
    await tester.pump();
    expect(composerBottom(tester), closeTo(screenHeight - keyboard, 0.01));

    // Settled: no jump on the first frame, then a glide.
    await tester.pump(const Duration(milliseconds: 130));
    expect(composerBottom(tester), closeTo(screenHeight - keyboard, 0.01));
    await tester.pump(const Duration(milliseconds: 50));
    final midway = composerBottom(tester);
    expect(midway, greaterThan(screenHeight - keyboard));
    expect(midway, lessThan(screenHeight - 260));
    await tester.pumpAndSettle();
    expect(composerBottom(tester), closeTo(screenHeight - 260, 0.01));
    expect(find.byKey(attachKey), findsNothing);
  });

  testWidgets('losing focus ends the wait for the keyboard', (tester) async {
    await pumpLayout(tester);
    await openAttachmentsOverKeyboard(tester);
    focus.requestFocus();
    attach.value = false;
    await tester.pump();
    focus.unfocus();
    // Well under the 600 ms hardware-keyboard fallback.
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump();
    expect(find.byKey(attachKey), findsNothing);
    expect(composerBottom(tester), screenHeight - homeIndicator);
  });

  testWidgets('no keyboard (hardware keyboard): the panel slides away',
      (tester) async {
    await pumpLayout(tester);
    await openAttachmentsOverKeyboard(tester);
    focus.requestFocus();
    attach.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(attachKey), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.byKey(attachKey), findsNothing);
    expect(composerBottom(tester), screenHeight - homeIndicator);
  });

  testWidgets('a panel does not shift a host composer with its own SafeArea',
      (tester) async {
    await pumpLayout(tester);
    await openAttachmentsOverKeyboard(tester);
    expect(composerMedia!.padding.bottom, 0);
    expect(composerBottom(tester), closeTo(screenHeight - keyboard, 0.01));

    attach.value = false;
    await tester.pumpAndSettle();
    expect(composerMedia!.padding.bottom, homeIndicator);
    expect(composerBottom(tester), screenHeight - homeIndicator);
  });

  testWidgets('panel swaps and keyboard frames do not rebuild the content',
      (tester) async {
    await pumpLayout(tester);
    final builds = contentBuilds;
    await openAttachmentsOverKeyboard(tester);
    emoji.value = true;
    attach.value = false;
    await tester.pumpAndSettle();
    expect(contentBuilds, builds);
  });

  testWidgets('a search field in the emoji board stays above the keyboard',
      (tester) async {
    await pumpLayout(tester);
    await showKeyboard(tester);
    emoji.value = true;
    await tester.pump();
    focus.unfocus();
    setKeyboard(tester, 0);
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byKey(searchKey));
    for (final inset in [120.0, 250.0, keyboard]) {
      await tester.pump(const Duration(milliseconds: 100));
      setKeyboard(tester, inset);
      await tester.pump();
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 200));

    const keyboardTop = screenHeight - keyboard;
    final search = tester.getRect(find.byKey(searchKey));
    expect(search.bottom, lessThanOrEqualTo(keyboardTop));
    expect(search.top, greaterThanOrEqualTo(composerBottom(tester) - 0.01));
    // The panel fits the strip above the keyboard.
    expect(
      tester.getRect(find.byKey(emojiKey)).bottom,
      closeTo(keyboardTop, 0.01),
    );

    // Tapping the composer moves focus there; the keyboard stays.
    focus.requestFocus();
    emoji.value = false;
    await tester.pump();
    expect(composerBottom(tester), lessThan(keyboardTop));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(composerBottom(tester), closeTo(keyboardTop, 0.01));
  });

  testWidgets('closing the emoji board releases its search field',
      (tester) async {
    await pumpLayout(tester);
    emoji.value = true;
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(searchKey));
    await tester.pump();
    final search = FocusManager.instance.primaryFocus!;
    emoji.value = false;
    await tester.pumpAndSettle();
    expect(search.hasFocus, isFalse);
    expect(composerBottom(tester), screenHeight - homeIndicator);
  });

  group('measured keyboard height', () {
    double panelHeight(WidgetTester tester) =>
        IsmChatUtility.composerPanelHeight(
          tester.element(find.byType(IsmChatComposerPanelLayout)),
        );

    testWidgets('only a settled keyboard counts', (tester) async {
      await pumpLayout(tester);
      final fallback = panelHeight(tester);
      for (final inset in [160.0, 220.0, 300.0]) {
        setKeyboard(tester, inset);
        await tester.pump(const Duration(milliseconds: 50));
        expect(panelHeight(tester), fallback, reason: 'inset $inset');
      }
      await tester.pump(const Duration(milliseconds: 200));
      expect(panelHeight(tester), 300);
    });

    testWidgets('a keyboard shorter than the fallback is matched exactly',
        (tester) async {
      await pumpLayout(tester);
      await showKeyboard(tester, 216);
      expect(panelHeight(tester), 216);
    });

    testWidgets('accessory bars are ignored', (tester) async {
      await pumpLayout(tester);
      final fallback = panelHeight(tester);
      await showKeyboard(tester, 69);
      expect(panelHeight(tester), fallback);
    });

    testWidgets("another screen's keyboard is ignored", (tester) async {
      await pumpLayout(tester);
      await showKeyboard(tester);
      setKeyboard(tester, 0);
      // ignore: unawaited_futures
      IsmChatConfig.kNavigatorKey.currentState!.push(
        PageRouteBuilder<void>(
          opaque: false,
          pageBuilder: (_, __, ___) => const SizedBox.expand(),
        ),
      );
      await tester.pumpAndSettle();
      setKeyboard(tester, 400);
      await tester.pump(const Duration(milliseconds: 200));
      expect(panelHeight(tester), keyboard);
    });

    testWidgets('each orientation has its own height', (tester) async {
      await pumpLayout(tester);
      await showKeyboard(tester);
      setKeyboard(tester, 0);
      tester.view.physicalSize = const Size(screenHeight, 400);
      await tester.pump(const Duration(milliseconds: 200));
      // Not measured yet: the fallback, at most half the screen.
      expect(panelHeight(tester), lessThanOrEqualTo(200 + homeIndicator));
      await showKeyboard(tester, 210);
      expect(panelHeight(tester), 210);

      setKeyboard(tester, 0);
      tester.view.physicalSize = const Size(400, screenHeight);
      await tester.pump(const Duration(milliseconds: 200));
      expect(panelHeight(tester), keyboard);
    });
  });
}
