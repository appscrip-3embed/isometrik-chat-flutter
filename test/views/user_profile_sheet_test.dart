import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// Keeps the UI-test overrides and adds host profile actions.
void _setHostActions(UserProfileActionsBuilder? builder) {
  final current = IsmChatProperties.chatPageProperties;
  IsmChatProperties.chatPageProperties = IsmChatPageProperties(
    header: current.header,
    attachments: current.attachments,
    features: current.features,
    messageStatus: current.messageStatus,
    userProfileActionsBuilder: builder,
  );
}

Future<void> _openSheet(
  WidgetTester tester,
  ChatTestContext ctx,
  UserDetails target, {
  IsmChatMessageModel? source,
}) async {
  ctx.page.conversation = groupConversation();
  // Completes when the sheet closes; do not await.
  unawaited(ctx.page.showUserProfileSheet(target, sourceMessage: source));
  await settle(tester, rounds: 4);
}

void main() {
  chatTestWidgets('sheet shows name, identifier, Message and Info',
      (tester, ctx) async {
    await _openSheet(tester, ctx, user());

    expect(find.byType(IsmChatUserProfileSheet), findsOneWidget);
    expect(find.text(kOpponentName), findsOneWidget);
    expect(find.text('$kOpponentId@test.com'), findsOneWidget);
    expect(find.text(IsmChatStrings.message), findsOneWidget);
    expect(find.text(IsmChatStrings.info), findsOneWidget);
    // No host builder → Message is the only quick action.
    expect(find.byType(IsmChatInfoAction), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, useDatabase: false);

  chatTestWidgets('host actions render in order; tap closes sheet and runs it',
      (tester, ctx) async {
    final calls = <String>[];
    UserDetails? builtFor;
    _setHostActions((context, profiled, conversation) {
      builtFor = profiled;
      return [
        IsmChatProfileAction(
          icon: const Icon(Icons.call_outlined),
          label: 'Voice',
          onTap: () => calls.add('voice'),
        ),
        IsmChatProfileAction(
          icon: const Icon(Icons.videocam_outlined),
          label: 'Video',
          onTap: () => calls.add('video'),
        ),
      ];
    });

    await _openSheet(tester, ctx, user());

    expect(builtFor?.userId, kOpponentId);
    expect(find.byType(IsmChatInfoAction), findsNWidgets(3));
    final voiceX = tester.getCenter(find.text('Voice')).dx;
    final videoX = tester.getCenter(find.text('Video')).dx;
    final messageX = tester.getCenter(find.text(IsmChatStrings.message)).dx;
    expect(messageX < voiceX && voiceX < videoX, isTrue);

    await tester.tap(find.text('Video'));
    await settle(tester, rounds: 3);

    expect(calls, ['video']);
    expect(find.byType(IsmChatUserProfileSheet), findsNothing);
    expect(tester.takeException(), isNull);
  }, useDatabase: false);

  chatTestWidgets('no sheet for the logged-in user', (tester, ctx) async {
    await _openSheet(tester, ctx, me());

    expect(find.byType(IsmChatUserProfileSheet), findsNothing);
  }, useDatabase: false);

  chatTestWidgets('no sheet while messages are being selected',
      (tester, ctx) async {
    ctx.page.isMessageSeleted = true;
    await _openSheet(tester, ctx, user());

    expect(find.byType(IsmChatUserProfileSheet), findsNothing);
    ctx.page.isMessageSeleted = false;
  }, useDatabase: false);

  chatTestWidgets('@mention tap opens the profile sheet', (tester, ctx) async {
    ctx.page.conversation = groupConversation();
    final mentioned = user();
    final source = message(
      body: 'hi @$kOpponentName',
      sentByMe: true,
      isGroup: true,
      conversationId: kGroupConversationId,
      mentionedUsers: [mentioned],
    );

    unawaited(ctx.page.onMentionLinkTapped(source, '@$kOpponentName'));
    await settle(tester, rounds: 4);

    expect(find.byType(IsmChatUserProfileSheet), findsOneWidget);
    expect(find.text(kOpponentName), findsOneWidget);
  }, useDatabase: false);

  chatTestWidgets('a mention is shown without the @ and still opens the profile',
      (tester, ctx) async {
    ctx.page.conversation = groupConversation();
    final source = message(
      body: 'hi @$kOpponentName',
      sentByMe: true,
      isGroup: true,
      conversationId: kGroupConversationId,
      mentionedUsers: [user()],
    );
    await pumpSdkScreen(
      tester,
      child: Scaffold(
        body: IsmChatMentionRichText(
          body: source.body,
          style: const TextStyle(),
          message: source,
        ),
      ),
    );

    TapGestureRecognizer? tap;
    final rich = tester.widget<RichText>(
      find.descendant(
        of: find.byType(IsmChatMentionRichText),
        matching: find.byType(RichText),
      ),
    );
    expect(rich.text.toPlainText(), 'hi $kOpponentName');
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == kOpponentName) {
        tap = span.recognizer as TapGestureRecognizer?;
      }
      return true;
    });
    tap!.onTap!();
    await settle(tester, rounds: 4);

    expect(find.byType(IsmChatUserProfileSheet), findsOneWidget);
  }, useDatabase: false);

  chatTestWidgets('contact info shows host actions after Message',
      (tester, ctx) async {
    _setHostActions(
      (context, profiled, conversation) => [
        IsmChatProfileAction(
          icon: const Icon(Icons.call_outlined),
          label: 'Voice',
          onTap: () {},
        ),
      ],
    );
    final conversation = directConversation();
    ctx.page.conversation = conversation;
    await pumpSdkScreen(
      tester,
      child: IsmChatUserInfo(
        user: conversation.opponentDetails,
        conversationId: conversation.conversationId ?? '',
        fromMessagePage: true,
      ),
      size: const Size(400, 1000),
    );

    expect(find.text(IsmChatStrings.message), findsOneWidget);
    expect(find.text('Voice'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('IsmChatInfoAction', () {
    testWidgets('iconWidget picks up the action colour', (tester) async {
      const accent = Color(0xFF123456);
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(375, 745),
          builder: (_, __) => MaterialApp(
            home: Scaffold(
              body: IsmChatInfoAction(
                iconWidget: const Icon(Icons.call_outlined),
                label: 'Voice',
                color: accent,
                onTap: () {},
              ),
            ),
          ),
        ),
      );

      final iconTheme = IconTheme.of(
        tester.element(find.byIcon(Icons.call_outlined)),
      );
      expect(iconTheme.color, accent);
      expect(iconTheme.size, 22);
    });

    test('asserts when neither icon nor iconWidget is set', () {
      expect(
        () => IsmChatInfoAction(label: 'x', onTap: () {}),
        throwsAssertionError,
      );
    });
  });
}
