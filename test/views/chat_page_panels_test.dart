import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/widgets/composer_buttons.dart';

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
    IsmChatComposerIcons composerIcons = const IsmChatComposerIcons(),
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
      composerIcons: composerIcons,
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
    expect(find.byType(IsmChatComposerStickerIcon), findsOneWidget);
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

  chatTestWidgets(
      'WhatsApp layout: camera hides while typing and mic becomes send',
      (tester, ctx) async {
    enableComposerFeatures();
    await mountChatPageForUi(tester, ctx);
    final field = find.descendant(
      of: find.byType(IsmChatMessageField),
      matching: find.byType(TextFormField),
    );
    final attach = find.byKey(const Key('ism-attach-button'));
    final camera = find.byKey(const Key('ism-camera-button'));
    final emoji = find.byKey(const ValueKey('ism-emoji-smile-icon'));

    // [+] (field · emoji) [camera] (mic)
    expect(find.byType(IsmChatComposerPlusIcon), findsOneWidget);
    expect(tester.getCenter(attach).dx, lessThan(tester.getTopLeft(field).dx));
    expect(
      tester.getCenter(emoji).dx,
      greaterThan(tester.getTopRight(field).dx),
    );
    expect(camera, findsOneWidget);
    expect(
      tester.getCenter(camera).dx,
      greaterThan(tester.getCenter(emoji).dx),
    );
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    expect(
      tester.getCenter(find.byIcon(Icons.mic_rounded)).dx,
      greaterThan(tester.getCenter(camera).dx),
    );

    ctx.page.chatInputController.text = 'hi';
    await tester.pumpAndSettle();
    expect(camera, findsNothing);
    expect(find.byIcon(Icons.mic_rounded), findsNothing);
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);

    ctx.page.chatInputController.clear();
    await tester.pumpAndSettle();
    expect(camera, findsOneWidget);
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('host composer icons replace the SDK icons',
      (tester, ctx) async {
    enableComposerFeatures(
      composerIcons: const IsmChatComposerIcons(
        attachment: Icon(Icons.add_circle_outline),
        camera: Icon(Icons.photo_camera),
        emoji: Icon(Icons.sticky_note_2_outlined),
        mic: Icon(Icons.keyboard_voice),
        send: Icon(Icons.arrow_upward),
      ),
    );
    await mountChatPageForUi(tester, ctx);
    expect(find.byIcon(Icons.add_circle_outline), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera), findsOneWidget);
    expect(find.byIcon(Icons.sticky_note_2_outlined), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_voice), findsOneWidget);
    expect(find.byType(IsmChatComposerPlusIcon), findsNothing);

    ctx.page.chatInputController.text = 'hi';
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_voice), findsNothing);
    ctx.page.chatInputController.clear();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a host composer from chatInputAreaBuilder replaces the SDK one',
      (tester, ctx) async {
    final current = IsmChatProperties.chatPageProperties;
    IsmChatProperties.chatPageProperties = IsmChatPageProperties(
      header: current.header,
      attachments: current.attachments,
      features: const [IsmChatFeature.emojiIcon, IsmChatFeature.audioMessage],
      chatInputAreaBuilder: (context, conversation, defaultComposer) =>
          TextField(
        key: const Key('host-composer'),
        controller: IsmChat.i.chatInputController,
      ),
    );
    await mountChatPageForUi(tester, ctx);
    expect(find.byKey(const Key('host-composer')), findsOneWidget);
    expect(find.byType(IsmChatMessageField), findsNothing);
    expect(find.byKey(const Key('ism-attach-button')), findsNothing);
    expect(find.byKey(const Key('ism-camera-button')), findsNothing);

    // Host composer still drives the SDK controller.
    await tester.enterText(find.byKey(const Key('host-composer')), 'hi');
    await tester.pump();
    expect(ctx.page.chatInputController.text, 'hi');
    ctx.page.chatInputController.clear();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('legacy messageFieldBuilder still replaces the SDK composer',
      (tester, ctx) async {
    final current = IsmChatProperties.chatPageProperties;
    IsmChatProperties.chatPageProperties = IsmChatPageProperties(
      header: current.header,
      attachments: current.attachments,
      // ignore: deprecated_member_use_from_same_package
      messageFieldBuilder: (context, conversation) =>
          const SizedBox(key: Key('legacy-composer'), height: 48),
    );
    await mountChatPageForUi(tester, ctx);
    expect(find.byKey(const Key('legacy-composer')), findsOneWidget);
    expect(find.byType(IsmChatMessageField), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('composer matches the WhatsApp geometry', (tester, ctx) async {
    enableComposerFeatures();
    await mountChatPageForUi(tester, ctx);
    final composer = tester.getRect(find.byType(IsmChatMessageField));
    final fieldBox = tester.getRect(
      find
          .ancestor(
            of: find.descendant(
              of: find.byType(IsmChatMessageField),
              matching: find.byType(TextFormField),
            ),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final attach = tester.getRect(find.byKey(const Key('ism-attach-button')));
    final camera = tester.getRect(find.byKey(const Key('ism-camera-button')));
    final emoji = tester.getCenter(
      find.byKey(const ValueKey('ism-emoji-smile-icon')),
    );
    final round = find.byType(IsmChatComposerRoundButton);
    final circle = tester.getRect(
      find.descendant(of: round, matching: find.byType(Container)).first,
    );

    // SDK defaults: sticker + camera glyphs, no placeholder.
    expect(find.byType(IsmChatComposerStickerIcon), findsOneWidget);
    expect(find.byType(IsmChatComposerCameraIcon), findsOneWidget);
    final input = tester.widget<TextField>(
      find.descendant(
        of: find.byType(IsmChatMessageField),
        matching: find.byType(TextField),
      ),
    );
    expect(input.decoration?.hintText, isNull);

    // Field: 32 tall single line, starts 47 from the edge.
    expect(fieldBox.height, _M.fieldHeight);
    expect(fieldBox.left - composer.left, _M.attachWidth);
    // + glyph centred ~23.5 from the edge, on the field's centre line.
    expect(attach.center.dx - composer.left, closeTo(23.5, 0.01));
    expect(attach.center.dy, closeTo(fieldBox.center.dy, 0.01));
    // Emoji: centre 20 in from the field's right edge.
    expect(fieldBox.right - emoji.dx, closeTo(20, 0.01));
    // Camera: centre 30 right of the field.
    expect(camera.center.dx - fieldBox.right, closeTo(30, 0.01));
    expect(camera.center.dy, closeTo(fieldBox.center.dy, 0.01));
    // Mic: 32 circle, 2 after the camera, 9 from the edge.
    expect(circle.size, const Size(_M.fieldHeight, _M.fieldHeight));
    expect(circle.left - camera.right, _M.cameraTrailingGap);
    expect(composer.right - circle.right, _M.trailingPadding);
    expect(circle.center.dy, closeTo(fieldBox.center.dy, 0.01));

    // Typing: camera gone, field grows to 8 before the send button.
    ctx.page.chatInputController.text = 'hi';
    await tester.pumpAndSettle();
    final typingField = tester.getRect(
      find
          .ancestor(
            of: find.descendant(
              of: find.byType(IsmChatMessageField),
              matching: find.byType(TextFormField),
            ),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final typingCircle = tester.getRect(
      find.descendant(of: round, matching: find.byType(Container)).first,
    );
    expect(typingCircle.left - typingField.right, _M.fieldToSendGap);
    expect(typingField.height, _M.fieldHeight);
    ctx.page.chatInputController.clear();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
  }, setUpApi: (api) => api.registerSendDefaults());
}

typedef _M = IsmChatComposerMetrics;
