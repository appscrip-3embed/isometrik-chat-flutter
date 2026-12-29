import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// Wire mention row as the API / MQTT sends it (no name, just the span).
UserDetails _wireMention(String userId, {int wordCount = 1, int order = 0}) =>
    UserDetails.fromMap({
      'userId': userId,
      'wordCount': wordCount,
      'order': order,
    });

LastMessageDetails _details(String body, {List<UserDetails>? mentions}) =>
    LastMessageDetails(
      showInConversation: true,
      sentAt: 1000,
      senderName: kOpponentName,
      senderId: kOpponentId,
      messageType: 0,
      messageId: 'msg-1',
      conversationId: kGroupConversationId,
      body: body,
      sentByMe: false,
      customType: IsmChatCustomMessageType.text,
      reactionType: '',
      mentionedUsers: mentions,
    );

/// The span painting exactly [text] inside the preview, plus the root style.
({TextSpan? span, TextStyle? root}) _findSpan(WidgetTester tester, String text) {
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    final root = rich.text;
    if (!root.toPlainText().contains(text)) continue;
    TextSpan? match;
    root.visitChildren((span) {
      if (span is TextSpan && span.text == text) {
        match = span;
        return false;
      }
      return true;
    });
    return (span: match, root: root.style);
  }
  return (span: null, root: null);
}

void main() {
  group('LastMessageDetails.mentionedUsers', () {
    test('parses wire rows and survives a toMap round trip', () {
      final details = LastMessageDetails.fromMap({
        'body': 'hi @Third Person',
        'conversationId': kGroupConversationId,
        'mentionedUsers': [
          {'userId': 'user-third', 'wordCount': 2, 'order': 0},
        ],
      });
      expect(details.mentionedUsers?.single.userId, 'user-third');
      expect(details.mentionedUsers?.single.wordCount, 2);

      final restored = LastMessageDetails.fromMap(details.toMap());
      expect(restored.mentionedUsers?.single.userId, 'user-third');
      expect(restored.mentionedUsers?.single.wordCount, 2);
    });

    test('missing or malformed rows give null', () {
      expect(LastMessageDetails.fromMap({'body': 'x'}).mentionedUsers, isNull);
      expect(
        LastMessageDetails.fromMap({
          'body': 'x',
          'mentionedUsers': ['bad'],
        }).mentionedUsers,
        isNull,
      );
    });

    test('copyWith drops mentions when the body changes without new ones', () {
      final base = _details(
        'hi @Third',
        mentions: [_wireMention('user-third')],
      );
      expect(base.copyWith(messageId: 'm2').mentionedUsers, hasLength(1));
      expect(base.copyWith(body: 'hi @Third').mentionedUsers, hasLength(1));
      expect(base.copyWith(body: 'another message').mentionedUsers, isNull);
      expect(
        base
            .copyWith(
              body: 'yo @Opp',
              mentionedUsers: [_wireMention(kOpponentId)],
            )
            .mentionedUsers
            ?.single
            .userId,
        kOpponentId,
      );
    });
  });

  group('IsmChatConversationCard last message mentions', () {
    chatTestWidgets('multi-word mention is bold in the subtitle colour',
        (tester, ctx) async {
      final conv = groupConversation().copyWith(
        lastMessageDetails: _details(
          'Hey @Third Person check this',
          mentions: [_wireMention('user-third', wordCount: 2)],
        ),
      );
      await pumpSdkScreen(
        tester,
        child: IsmChatConversationCard(
          conv,
          profileImageBuilder: testConversationProfileImage,
        ),
      );

      final found = _findSpan(tester, 'Third Person');
      expect(found.span, isNotNull);
      expect(found.span!.style?.fontWeight, FontWeight.bold);
      expect(
        found.span!.style?.color ?? found.root?.color,
        found.root?.color,
      );

      // The `@` is not shown.
      expect(_findSpan(tester, '@').root, isNull);

      final plain = _findSpan(tester, ' check this');
      expect(plain.span, isNotNull);
      expect(plain.span!.style?.fontWeight, isNot(FontWeight.bold));
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('without wire rows the @handle is still bold',
        (tester, ctx) async {
      final conv = groupConversation().copyWith(
        lastMessageDetails: _details('ping @Third now'),
      );
      await pumpSdkScreen(
        tester,
        child: IsmChatConversationCard(
          conv,
          profileImageBuilder: testConversationProfileImage,
        ),
      );
      expect(_findSpan(tester, '@Third').span?.style?.fontWeight,
          FontWeight.bold);
    }, setUpApi: (api) => api.registerSendDefaults());

    chatTestWidgets('emails and host-rewritten subtitles stay plain',
        (tester, ctx) async {
      final conv = groupConversation().copyWith(
        lastMessageDetails: _details('mail me at a@b.com'),
      );
      await pumpSdkScreen(
        tester,
        child: Column(
          children: [
            IsmChatConversationCard(
              conv,
              profileImageBuilder: testConversationProfileImage,
            ),
            IsmChatConversationCard(
              groupConversation().copyWith(
                lastMessageDetails: _details(
                  'Hey @Third',
                  mentions: [_wireMention('user-third')],
                ),
              ),
              profileImageBuilder: testConversationProfileImage,
              subtitle: (_, __, body) => 'Custom: $body',
            ),
          ],
        ),
      );
      expect(find.text('mail me at a@b.com'), findsOneWidget);
      expect(find.text('Custom: Hey @Third'), findsOneWidget);
      expect(_findSpan(tester, '@Third').span, isNull);
    }, setUpApi: (api) => api.registerSendDefaults());
  });
}
