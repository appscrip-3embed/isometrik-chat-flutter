import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

const _hl = Color(0xFFFFC94D);

List<TextSpan> _split(TextSpan span, String query) =>
    IsmChatMentionRichText.highlightSpans(span, query: query, color: _hl)
        .cast<TextSpan>();

/// Background-highlighted pieces of [spans].
List<String> _hits(List<TextSpan> spans) => [
      for (final s in spans)
        if (s.style?.backgroundColor == _hl) s.text!,
    ];

/// Every [TextSpan] leaf rendered by [IsmChatMentionRichText] widgets.
List<TextSpan> _renderedSpans(WidgetTester tester) {
  final leaves = <TextSpan>[];
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    rich.text.visitChildren((span) {
      if (span is TextSpan && (span.text ?? '').isNotEmpty) leaves.add(span);
      return true;
    });
  }
  return leaves;
}

void main() {
  group('IsmChatMentionRichText.highlightSpans', () {
    const style = TextStyle(fontSize: 14);

    test('case-insensitive, every hit, text preserved', () {
      final pieces =
          _split(const TextSpan(text: 'Hey you, hEY!', style: style), 'hey');
      expect(pieces.map((e) => e.text).join(), 'Hey you, hEY!');
      expect(_hits(pieces), ['Hey', 'hEY']);
      // Same font everywhere: only the background differs.
      expect(pieces.every((e) => e.style?.fontSize == 14), isTrue);
    });

    test('no hit / empty query / no color → the span itself', () {
      const span = TextSpan(text: 'hello', style: style);
      expect(_split(span, 'xyz'), [span]);
      expect(_split(span, '  '), [span]);
      expect(
        IsmChatMentionRichText.highlightSpans(span, query: 'he', color: null),
        [span],
      );
    });

    test('keeps the tap recognizer on every piece of a link', () {
      final recognizer = TapGestureRecognizer();
      addTearDown(recognizer.dispose);
      final pieces = _split(
        TextSpan(text: 'www.hey.com', style: style, recognizer: recognizer),
        'hey',
      );
      expect(pieces, hasLength(3));
      expect(pieces.every((e) => e.recognizer == recognizer), isTrue);
    });
  });

  group('in-chat search UI', () {
    setUp(configureChatSdk);
    tearDown(resetChatSdk);

    testWidgets('highlightQuery paints matches in a bubble body',
        (tester) async {
      await pumpChatHost(
        tester,
        child: const IsmChatMentionRichText(
          body: 'Things to do: hey and HEY',
          style: TextStyle(),
          highlightQuery: 'hey',
          highlightColor: _hl,
        ),
      );
      expect(_hits(_renderedSpans(tester)), ['hey', 'HEY']);
    });

    chatTestWidgets(
      'match bar shows "1 of 2 matches" and enables only ▲ at the newest',
      (tester, ctx) async {
        seedChatPageForUi(ctx.page);
        ctx.api.onDynamic('GET', '/chat/messages', (request) {
          if (request.url.queryParameters.containsKey('searchTag')) {
            return FakeResponse.json({
              'messages': [
                messageJson(messageId: 'n', body: 'hey', sentAt: 3000),
                messageJson(messageId: 'o', body: 'hey', sentAt: 1000),
              ],
            });
          }
          return FakeResponse.json({'messages': <Object>[]});
        });
        await pumpSdkScreen(
          tester,
          child: const Scaffold(
            appBar: IsmChatMessageSearchHeader(),
            bottomNavigationBar: IsmChatMessageSearchNavBar(),
          ),
        );
        ctx.page.startMessageSearch();
        await tester.enterText(find.byType(TextField), 'hey');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await pumpUntil(
          tester,
          () =>
              ctx.page.messageSearchQuery == 'hey' &&
              !ctx.page.isMessageSearchLoading &&
              !ctx.page.isJumpingToMatch,
        );
        await tester.pump();

        expect(
          find.text(IsmChatStrings.searchMatchesCount(1, '2')),
          findsOneWidget,
        );
        IconButton arrow(IconData icon) => tester.widget<IconButton>(
              find.ancestor(
                of: find.byIcon(icon),
                matching: find.byType(IconButton),
              ),
            );
        expect(arrow(Icons.keyboard_arrow_up_rounded).onPressed, isNotNull);
        expect(arrow(Icons.keyboard_arrow_down_rounded).onPressed, isNull);

        await tester.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
        await pumpUntil(tester, () => !ctx.page.isJumpingToMatch);
        await tester.pump();
        expect(
          find.text(IsmChatStrings.searchMatchesCount(2, '2')),
          findsOneWidget,
        );

        // WhatsApp: no back button; a filled ⓧ in the field clears the
        // text (search stays open), the round × next to it closes search.
        expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);
        await tester.tap(find.byIcon(Icons.cancel));
        await tester.pump();
        expect(ctx.page.messageSearchTextController.text, isEmpty);
        expect(ctx.page.messageSearchQuery, isEmpty);
        expect(ctx.page.isInMessageSearch, isTrue);
        expect(find.byIcon(Icons.cancel), findsNothing);

        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pump(const Duration(seconds: 1));
        expect(ctx.page.isInMessageSearch, isFalse);
      },
      setUpApi: (api) => api.registerSendDefaults(),
    );
  });
}
