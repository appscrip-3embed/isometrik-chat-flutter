import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/composer_keyboard.dart';

import '../helpers/keyboard_calls.dart';
import '../helpers/test_bootstrap.dart';

/// Order of the messages sent to the platform when the keyboard and a
/// composer panel trade places: on iOS "skip the slide" must come first.
void main() {
  const channel = MethodChannel('isometrik_chat_flutter');
  const skip = skipKeyboardSlide;
  late List<String> calls;
  late FocusNode focus;

  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  Future<void> pumpField(WidgetTester tester, {VoidCallback? onTap}) async {
    focus = FocusNode();
    addTearDown(focus.dispose);
    await pumpChatHost(
      tester,
      child: TextField(focusNode: focus, onTap: onTap),
    );
    calls = recordKeyboardCalls();
  }

  void setKeyboard(WidgetTester tester, double inset) =>
      tester.view.viewInsets = FakeViewPadding(bottom: inset);

  /// Focused field with the keyboard up; earlier calls dropped.
  Future<void> showKeyboard(WidgetTester tester) async {
    focus.requestFocus();
    await tester.pump();
    setKeyboard(tester, 340);
    await tester.pump();
    calls.clear();
  }

  const ios = TargetPlatformVariant({TargetPlatform.iOS});
  const android = TargetPlatformVariant({TargetPlatform.android});

  testWidgets('panel -> keyboard: skip comes before show', (tester) async {
    await pumpField(tester);
    IsmChatComposerKeyboard.show(focus, overPanel: true);
    await tester.pump();
    expect(calls, [skip, 'TextInput.show']);
  }, variant: ios);

  testWidgets('field tap over a panel: skip comes before show', (tester) async {
    await pumpField(
      tester,
      onTap: () => IsmChatComposerKeyboard.prepareShowOverPanel(focus),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(calls, [skip, 'TextInput.show']);
  }, variant: ios);

  testWidgets('keyboard -> panel: hides after two frames, skip first',
      (tester) async {
    await pumpField(tester);
    await showKeyboard(tester);
    IsmChatComposerKeyboard.hideBehindPanel(() => true);
    expect(calls, isEmpty);
    expect(focus.hasFocus, isTrue);
    await tester.pump();
    expect(calls, isEmpty, reason: 'the panel is only being painted');
    // The second frame is scheduled by the helper itself.
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump();
    await tester.pump();
    expect(calls, [skip, 'TextInput.hide']);
    expect(focus.hasFocus, isFalse);
  }, variant: ios);

  testWidgets('closing the panel during the wait keeps the keyboard',
      (tester) async {
    await pumpField(tester);
    await showKeyboard(tester);
    var isOpen = true;
    IsmChatComposerKeyboard.hideBehindPanel(() => isOpen);
    await tester.pump();
    isOpen = false;
    await tester.pump();
    await tester.pump();
    expect(calls, isEmpty);
    expect(focus.hasFocus, isTrue);
  }, variant: ios);

  testWidgets('no skip without a swap', (tester) async {
    await pumpField(tester);
    // Panel from rest: nothing to hide.
    IsmChatComposerKeyboard.hideBehindPanel(() => true);
    await tester.pump();
    // Keyboard from rest keeps its normal slide.
    IsmChatComposerKeyboard.show(focus, overPanel: false);
    await tester.pump();
    expect(calls, ['TextInput.show']);

    // Already up (e.g. focus moves from panel search to the composer).
    await showKeyboard(tester);
    focus.unfocus();
    await tester.pump();
    calls.clear();
    IsmChatComposerKeyboard.show(focus, overPanel: true);
    await tester.pump();
    expect(calls, isNot(contains(skip)));
  }, variant: ios);

  testWidgets('Android keeps its own animation', (tester) async {
    await pumpField(tester);
    IsmChatComposerKeyboard.show(focus, overPanel: true);
    await tester.pump();
    await showKeyboard(tester);
    IsmChatComposerKeyboard.hideBehindPanel(() => true);
    for (var i = 0; i < 3; i++) {
      await tester.pump();
    }
    expect(calls, ['TextInput.hide']);
  }, variant: android);

  testWidgets('a missing plugin still shows the keyboard', (tester) async {
    await pumpField(tester);
    messenger().setMockMethodCallHandler(channel, null);
    IsmChatComposerKeyboard.show(focus, overPanel: true);
    await tester.pumpAndSettle();
    expect(calls, ['TextInput.show']);
    expect(focus.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  }, variant: ios);

  group('saved keyboard height', () {
    late IsmChatDBWrapper db;

    setUp(() async {
      configureChatSdk(useDatabase: true);
      IsmChatUtility.resetComposerKeyboardMetricsForTest();
      db = await openTestDatabase();
    });
    tearDown(IsmChatUtility.resetComposerKeyboardMetricsForTest);

    test('is written per orientation and restored after a restart', () async {
      IsmChatUtility.recordSettledKeyboardInset(336);
      IsmChatUtility.recordSettledKeyboardInset(
        209,
        orientation: Orientation.landscape,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await db.getKeyboardHeight('portrait'), 336);
      expect(await db.getKeyboardHeight('landscape'), 209);
    });

    test('accessory bars are never saved', () async {
      IsmChatUtility.recordSettledKeyboardInset(69);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await db.getKeyboardHeight('portrait'), isNull);
    });

    test('an unreadable value is treated as not saved', () async {
      await db.userDetailsBox.put(
        '${IsmChatStrings.keyboardHeightKeyPrefix}portrait',
        'not-a-number',
      );
      expect(await db.getKeyboardHeight('portrait'), isNull);
    });

    test('does not show up as a draft', () async {
      await db.saveKeyboardHeight('portrait', 336);
      expect(await db.getAllDrafts(), isEmpty);
    });

    testWidgets('restores, but a newer measurement wins', (tester) async {
      await tester.runAsync(() async {
        await db.saveKeyboardHeight('portrait', 310);
        await db.saveKeyboardHeight('landscape', 205);
      });
      await pumpChatHost(tester);
      double height() => IsmChatUtility.composerPanelHeight(
            tester.element(find.byType(Scaffold)),
          );

      // Measured while the saved values are still loading.
      await tester.runAsync(() async {
        final restoring = IsmChatUtility.restoreKeyboardHeights();
        IsmChatUtility.recordSettledKeyboardInset(345);
        await restoring;
      });
      expect(height(), 345);
      tester.view.physicalSize = const Size(800, 400);
      await tester.pump();
      expect(height(), 205);
    });
  });
}
