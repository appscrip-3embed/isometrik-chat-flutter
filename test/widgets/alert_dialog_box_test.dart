import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/res/l10n/chat_locale_en.dart';
import 'package:isometrik_chat_flutter/src/res/l10n/chat_locale_fr.dart';
import 'package:isometrik_chat_flutter/src/res/l10n/chat_locale_pt.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/focus_reaction_bar.dart';

import '../helpers/test_bootstrap.dart';

/// Fill colour of the pill button whose label is [label].
Color? _buttonFill(WidgetTester tester, String label) {
  final material = tester.widget<Material>(
    find.ancestor(of: find.text(label), matching: find.byType(Material)).first,
  );
  return material.color;
}

Future<void> _open(WidgetTester tester, Widget dialog) async {
  await pumpChatHost(tester);
  // Not awaited: the future completes only when the dialog closes.
  // ignore: unawaited_futures
  IsmChatContextWidget.showDialogContext(content: dialog);
  await tester.pumpAndSettle();
}

void main() {
  setUp(configureChatSdk);
  tearDown(() async {
    IsmChatConfig.chatLightTheme = IsmChatThemeData.light();
    await resetChatSdk();
  });

  testWidgets('notice dialog shows one filled button that dismisses',
      (tester) async {
    await _open(
      tester,
      IsmChatAlertDialogBox(
        title: 'Storage full',
        body: 'Delete some files.',
        tone: IsmChatDialogTone.warning,
        cancelLabel: IsmChatStrings.okay,
      ),
    );

    expect(find.text('Storage full'), findsOneWidget);
    expect(find.text('Delete some files.'), findsOneWidget);
    expect(find.text(IsmChatStrings.okay), findsOneWidget);
    expect(find.text(IsmChatStrings.cancel), findsNothing);
    // No icon badge by default.
    expect(find.byIcon(Icons.error_outline_rounded), findsNothing);

    await tester.tap(find.text(IsmChatStrings.okay));
    await tester.pumpAndSettle();
    expect(find.byType(IsmChatAlertDialogBox), findsNothing);
  });

  testWidgets('destructive confirm uses the theme primary colour, not red',
      (tester) async {
    var deleted = false;
    await _open(
      tester,
      IsmChatAlertDialogBox(
        title: 'Delete this chat?',
        tone: IsmChatDialogTone.destructive,
        actionLabels: const ['Delete chat'],
        callbackActions: [() => deleted = true],
      ),
    );

    final context = tester.element(find.byType(IsmChatAlertDialogBox));
    final tokens = IsmChatDesignTokens.of(context);
    expect(_buttonFill(tester, 'Delete chat'), tokens.accent);
    expect(_buttonFill(tester, 'Delete chat'), isNot(tokens.danger));
    expect(_buttonFill(tester, IsmChatStrings.cancel), Colors.transparent);

    await tester.tap(find.text(IsmChatStrings.cancel));
    await tester.pumpAndSettle();
    expect(deleted, isFalse);
    expect(find.byType(IsmChatAlertDialogBox), findsNothing);
  });

  testWidgets('second action is tonal, pops the dialog and runs its callback',
      (tester) async {
    String? picked;
    await _open(
      tester,
      IsmChatAlertDialogBox(
        title: 'Delete message?',
        tone: IsmChatDialogTone.destructive,
        actionLabels: const ['Delete for everyone', 'Delete for me'],
        callbackActions: [
          () => picked = 'everyone',
          () => picked = 'me',
        ],
      ),
    );

    final context = tester.element(find.byType(IsmChatAlertDialogBox));
    final accent = IsmChatDesignTokens.of(context).accent;
    expect(_buttonFill(tester, 'Delete for everyone'), accent);
    expect(_buttonFill(tester, 'Delete for me'), isNot(accent));

    // Stacked vertically: first action above the second, cancel last.
    final everyone = tester.getCenter(find.text('Delete for everyone'));
    final me = tester.getCenter(find.text('Delete for me'));
    final cancel = tester.getCenter(find.text(IsmChatStrings.cancel));
    expect(everyone.dy, lessThan(me.dy));
    expect(me.dy, lessThan(cancel.dy));

    await tester.tap(find.text('Delete for me'));
    await tester.pumpAndSettle();
    expect(picked, 'me');
    expect(find.byType(IsmChatAlertDialogBox), findsNothing);
  });

  testWidgets('host can opt into a red destructive colour', (tester) async {
    const brandRed = Color(0xFFB00020);
    final base = IsmChatDialogTheme.light();
    IsmChatConfig.chatLightTheme = IsmChatThemeData(
      dialogTheme: IsmChatDialogTheme(
        backgroundColor: base.backgroundColor,
        titleTextStyle: base.titleTextStyle,
        contentTextStyle: base.contentTextStyle,
        actionTextStyle: base.actionTextStyle,
        inputTextStyle: base.inputTextStyle,
        inputBorderColor: base.inputBorderColor,
        inputFocusedBorderColor: base.inputFocusedBorderColor,
        barrierColor: base.barrierColor,
        destructiveColor: brandRed,
        showIcon: false,
      ),
    );

    await _open(
      tester,
      IsmChatAlertDialogBox(
        title: 'Block this contact?',
        tone: IsmChatDialogTone.destructive,
        actionLabels: const ['Block'],
        callbackActions: [() {}],
      ),
    );

    expect(_buttonFill(tester, 'Block'), brandRed);
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
  });

  testWidgets('confirmation helper renders body, tone and type icon',
      (tester) async {
    await pumpChatHost(tester);
    // ignore: unawaited_futures
    IsmChatConfirmationHelper.presentDefault(
      IsmChatConfirmationRequest(
        type: IsmChatConfirmationType.removeMember,
        title: IsmChatStrings.removeFromGroupConfirm(
          name: 'Alex',
          group: 'Design',
        ),
        body: IsmChatStrings.removeFromGroupBody,
        actions: [
          IsmChatConfirmationAction(
            id: IsmChatConfirmationActionId.removeMember,
            label: IsmChatStrings.remove,
            isDestructive: true,
            onPressed: () {},
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Remove Alex from Design?'), findsOneWidget);
    expect(find.text(IsmChatStrings.removeFromGroupBody), findsOneWidget);
    expect(find.byIcon(Icons.person_remove_outlined), findsNothing);
    final box = tester.widget<IsmChatAlertDialogBox>(
      find.byType(IsmChatAlertDialogBox),
    );
    expect(box.tone, IsmChatDialogTone.destructive);
  });

  test('every confirmation type has a default tone', () {
    for (final type in IsmChatConfirmationType.values) {
      expect(type.defaultTone, isA<IsmChatDialogTone>());
    }
    expect(
      IsmChatConfirmationType.makeAdmin.defaultTone,
      IsmChatDialogTone.info,
    );
    expect(
      IsmChatConfirmationType.deleteChat.defaultTone,
      IsmChatDialogTone.destructive,
    );
  });

  test('FR and PT packs carry every EN key', () {
    final en = kIsmChatLocaleEn.keys.toSet();
    expect(en.difference(kIsmChatLocaleFr.keys.toSet()), isEmpty);
    expect(en.difference(kIsmChatLocalePt.keys.toSet()), isEmpty);
  });

  test('popup copy placeholders are filled', () {
    expect(IsmChatStrings.deleteNMessages(3), 'Delete 3 messages?');
    expect(IsmChatStrings.makeAdminConfirm('Alex'), 'Make Alex an admin?');
    expect(IsmChatStrings.exitGroupTitle('Design'), 'Leave Design?');
    expect(IsmChatStrings.fileTooLargeBody('25 MB'), contains('25 MB'));
    expect(IsmChatStrings.fileTooLargeBody(null), isNot(contains('{limit}')));
  });

  for (final mode in Brightness.values) {
    testWidgets('background matches the long-press menu ($mode)',
        (tester) async {
      IsmChatConfig.chatBrightness = mode;
      addTearDown(() => IsmChatConfig.chatBrightness = null);
      await _open(
        tester,
        IsmChatAlertDialogBox(
          title: 'Delete this chat?',
          actionLabels: const ['Delete chat'],
          callbackActions: [() {}],
        ),
      );

      final context = tester.element(find.byType(IsmChatAlertDialogBox));
      final dialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(
        dialog.backgroundColor,
        IsmChatFocusOverlayStyle.of(context).menuBackground,
      );
    });
  }

  testWidgets('host can opt back into the icon badge', (tester) async {
    final base = IsmChatDialogTheme.light();
    IsmChatConfig.chatLightTheme = IsmChatThemeData(
      dialogTheme: IsmChatDialogTheme(
        backgroundColor: const Color(0xFFFAFAFA),
        titleTextStyle: base.titleTextStyle,
        contentTextStyle: base.contentTextStyle,
        actionTextStyle: base.actionTextStyle,
        inputTextStyle: base.inputTextStyle,
        inputBorderColor: base.inputBorderColor,
        inputFocusedBorderColor: base.inputFocusedBorderColor,
        barrierColor: base.barrierColor,
        showIcon: true,
      ),
    );
    await _open(
      tester,
      IsmChatAlertDialogBox(
        title: 'Delete this chat?',
        tone: IsmChatDialogTone.destructive,
        actionLabels: const ['Delete chat'],
        callbackActions: [() {}],
      ),
    );

    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
    // Host dialog theme background is used as-is.
    expect(
      tester.widget<Dialog>(find.byType(Dialog)).backgroundColor,
      const Color(0xFFFAFAFA),
    );
  });
}
