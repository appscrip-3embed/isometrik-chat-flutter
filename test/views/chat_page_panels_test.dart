import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/keyboard_calls.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// Keyboard / emoji / attachment swaps on the real chat page. Sizing rules
/// are covered by `composer_panel_layout_test.dart`.
void main() {
  const screenHeight = 800.0;
  const keyboard = 340.0;

  setUp(IsmChatUtility.resetComposerKeyboardMetricsForTest);
  tearDown(IsmChatUtility.resetComposerKeyboardMetricsForTest);

  void setKeyboard(WidgetTester tester, double inset) =>
      tester.view.viewInsets = FakeViewPadding(bottom: inset);

  double composerBottom(WidgetTester tester) =>
      tester.getBottomLeft(find.byType(IsmChatMessageField)).dy;

  void enableComposerFeatures({
    Future<bool> Function(BuildContext, IsmChatConversationModel?)?
        isSendMediaAllowed,
  }) {
    final current = IsmChatProperties.chatPageProperties;
    IsmChatProperties.chatPageProperties = IsmChatPageProperties(
      header: current.header,
      attachments: current.attachments,
      features: const [
        IsmChatFeature.emojiIcon,
        IsmChatFeature.audioMessage,
      ],
      isSendMediaAllowed: isSendMediaAllowed,
    );
  }

  Future<void> showKeyboard(
    WidgetTester tester,
    ChatTestContext ctx,
  ) async {
    ctx.page.messageFocusNode.requestFocus();
    setKeyboard(tester, keyboard);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  chatTestWidgets(
      'keyboard -> attachments -> keyboard keeps the composer still',
      (tester, ctx) async {
    await mountChatPageForUi(tester, ctx);
    await showKeyboard(tester, ctx);
    final resting = composerBottom(tester);
    expect(resting, closeTo(screenHeight - keyboard, 0.01));

    await tester.tap(find.byKey(const Key('ism-attach-button')));
    await tester.pump();
    // Already behind the keyboard, at full height, while it is still up.
    final panel = find.byKey(const Key('ism-attachment-board'));
    expect(tester.getRect(panel).bottom, closeTo(screenHeight, 0.01));
    expect(tester.getRect(panel).height, closeTo(keyboard, 0.01));
    expect(ctx.page.messageFocusNode.hasFocus, isTrue);

    // Two frames later the field loses focus, which hides the keyboard.
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(ctx.page.messageFocusNode.hasFocus, isFalse);
    setKeyboard(tester, 0);
    await tester.pump();
    expect(composerBottom(tester), closeTo(resting, 0.01));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const Key('ism-attach-button')));
    await tester.pump();
    expect(ctx.page.showAttachmentBoard, isFalse);
    expect(ctx.page.messageFocusNode.hasFocus, isTrue);
    expect(composerBottom(tester), closeTo(resting, 0.01));
    expect(panel, findsOneWidget);
    setKeyboard(tester, keyboard);
    await tester.pump();
    expect(composerBottom(tester), closeTo(resting, 0.01));
    await tester.pump(const Duration(milliseconds: 300));
    expect(panel, findsNothing);
    expect(composerBottom(tester), closeTo(resting, 0.01));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('tapping the field swaps an open panel for the keyboard',
      (tester, ctx) async {
    await mountChatPageForUi(tester, ctx);
    ctx.page.toggleAttachmentBoard(true);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextFormField).first);
    await tester.pump();
    expect(ctx.page.isComposerPanelOpen, isFalse);
    expect(ctx.page.messageFocusNode.hasFocus, isTrue);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('iOS: every swap skips the keyboard slide first',
      (tester, ctx) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await mountChatPageForUi(tester, ctx);
      final calls = recordKeyboardCalls();
      final attach = find.byKey(const Key('ism-attach-button'));

      // From rest: the panel slides up, nothing to skip.
      await tester.tap(attach);
      await tester.pumpAndSettle();
      expect(calls, isEmpty);

      // Keyboard icon.
      await tester.tap(attach);
      await tester.pump();
      expect(calls, [skipKeyboardSlide, 'TextInput.show']);
      setKeyboard(tester, keyboard);
      await tester.pump(const Duration(milliseconds: 500));
      calls.clear();

      // Paperclip with the keyboard up.
      await tester.tap(attach);
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(calls, [skipKeyboardSlide, 'TextInput.hide']);
      setKeyboard(tester, 0);
      await tester.pump(const Duration(milliseconds: 500));
      calls.clear();

      // Field tap.
      await tester.tap(find.byType(TextFormField).first);
      await tester.pump();
      expect(calls, [skipKeyboardSlide, 'TextInput.show']);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('replying with a panel open swaps it for the keyboard',
      (tester, ctx) async {
    await mountChatPageForUi(tester, ctx);
    ctx.page.toggleAttachmentBoard(true);
    await tester.pumpAndSettle();
    ctx.page.onReplyTap(ctx.page.messages.first);
    await tester.pump();
    expect(ctx.page.isComposerPanelOpen, isFalse);
    expect(ctx.page.messageFocusNode.hasFocus, isTrue);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('an explicit close still hides the keyboard at once',
      (tester, ctx) async {
    await mountChatPageForUi(tester, ctx);
    await showKeyboard(tester, ctx);
    ctx.page.toggleEmojiBoard(false, false);
    await tester.pump();
    expect(ctx.page.messageFocusNode.hasFocus, isFalse);
    expect(ctx.page.showEmojiBoard, isFalse);
    setKeyboard(tester, 0);
    await tester.pump(const Duration(milliseconds: 200));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('panel swaps do not rebuild message rows',
      (tester, ctx) async {
    await mountChatPageForUi(tester, ctx);
    var rowBuilds = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is IsmChatMessage) rowBuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    try {
      ctx.page.toggleAttachmentBoard(true);
      await tester.pumpAndSettle();
      ctx.page.toggleEmojiBoard();
      await tester.pumpAndSettle();
      ctx.page.closeComposerPanels();
      await tester.pumpAndSettle();
      expect(rowBuilds, 0);

      // The probe works: a page update does rebuild them.
      ctx.page.messages = [...ctx.page.messages];
      await tester.pump();
      expect(rowBuilds, greaterThan(0));
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
    await tester.pumpAndSettle();
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a tap on the messages still closes the attachment panel',
      (tester, ctx) async {
    await mountChatPageForUi(tester, ctx);
    ctx.page.toggleAttachmentBoard(true);
    await tester.pumpAndSettle();
    // The list's own padding, not a message row (rows handle their taps).
    final list = tester.getTopLeft(
      find.byWidgetPredicate((w) => w is CustomScrollView && w.reverse).first,
    );
    await tester.tapAt(list + const Offset(200, 3));
    await tester.pumpAndSettle();
    expect(ctx.page.showAttachmentBoard, isFalse);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('the emoji icon only animates when it changes',
      (tester, ctx) async {
    enableComposerFeatures();
    await mountChatPageForUi(tester, ctx);
    final smile = find.byKey(const ValueKey('ism-emoji-smile-icon'));
    expect(smile, findsOneWidget);
    final element = tester.element(smile);

    // Rebuilds the composer without changing the icon.
    ctx.page.isreplying = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byIcon(Icons.emoji_emotions_rounded), findsOneWidget);
    expect(tester.element(smile), same(element));
    ctx.page.isreplying = false;
    await tester.pumpAndSettle();
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('recording from the emoji board does not raise the keyboard',
      (tester, ctx) async {
    // Stops right after the panels close, before the recorder plugin.
    enableComposerFeatures(isSendMediaAllowed: (_, __) async => false);
    await mountChatPageForUi(tester, ctx);
    ctx.page.toggleEmojiBoard();
    await tester.pumpAndSettle();
    expect(ctx.page.showEmojiBoard, isTrue);

    ctx.page.showSendButton = false;
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pumpAndSettle();
    expect(ctx.page.showEmojiBoard, isFalse);
    expect(ctx.page.messageFocusNode.hasFocus, isFalse);
  }, setUpApi: (api) => api.registerSendDefaults());
}
