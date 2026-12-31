import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// Join group, in place of the composer of a public group the user left.
void main() {
  LastMessageDetails lastEvent(IsmChatCustomMessageType type) =>
      LastMessageDetails(
        showInConversation: true,
        sentAt: 1700000000000,
        senderName: 'Me',
        messageType: 1,
        messageId: 'left-1',
        conversationId: kGroupConversationId,
        body: '',
        sentByMe: false,
        customType: type,
        userId: kMeId,
      );

  Future<void> mount(
    WidgetTester tester,
    ChatTestContext ctx, {
    IsmChatConversationType type = IsmChatConversationType.public,
    IsmChatCustomMessageType event = IsmChatCustomMessageType.memberLeave,
    bool enabled = true,
  }) async {
    final saved = IsmChatProperties.chatPageProperties;
    addTearDown(() => IsmChatProperties.chatPageProperties = saved);
    IsmChatProperties.chatPageProperties = IsmChatPageProperties(
      features: [if (enabled) IsmChatFeature.publicGroups],
    );
    await mountChatPageForUi(tester, ctx);
    ctx.page.conversation = groupConversation().copyWith(
      conversationType: type,
      leftMembers: [kMeId],
      lastMessageDetails: lastEvent(event),
    );
    ctx.page.isActionAllowed = true;
    await settle(tester);
  }

  chatTestWidgets('joining brings the composer back', (tester, ctx) async {
    ctx.api.on('PUT', '/chat/conversation/join', const FakeResponse('{}'));
    await mount(tester, ctx);
    expect(find.text(IsmChatStrings.rejoinGroupBody), findsOneWidget);
    expect(tester.getSize(find.byType(FilledButton)).height, 32);

    await tester.tap(find.text(IsmChatStrings.joinGroup));
    await settle(tester);
    expect(
      jsonDecode(ctx.api.requestsTo('/chat/conversation/join').single.body),
      {'conversationId': kGroupConversationId},
    );
    expect(ctx.page.isActionAllowed, isFalse);
    expect(ctx.page.conversation!.isCurrentUserOutOfGroup, isFalse);
    expect(find.text(IsmChatStrings.joinGroup), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 6));
  });

  chatTestWidgets('a refused join keeps the button', (tester, ctx) async {
    ctx.api.on(
      'PUT',
      '/chat/conversation/join',
      const FakeResponse('{}', status: 503),
    );
    await mount(tester, ctx);
    await tester.tap(find.text(IsmChatStrings.joinGroup));
    await settle(tester);
    expect(ctx.page.conversation!.isCurrentUserOutOfGroup, isTrue);
    expect(find.text(IsmChatStrings.joinGroup), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  chatTestWidgets('a private group has no Join', (tester, ctx) async {
    await mount(tester, ctx, type: IsmChatConversationType.private);
    expect(find.text(IsmChatStrings.joinGroup), findsNothing);
    expect(find.text(IsmChatStrings.leftGroupMessage), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  chatTestWidgets('someone an admin removed has no Join', (tester, ctx) async {
    await mount(tester, ctx, event: IsmChatCustomMessageType.removeMember);
    expect(find.text(IsmChatStrings.joinGroup), findsNothing);
    expect(find.text(IsmChatStrings.removeGroupMessage), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  chatTestWidgets('no Join unless the app adds public groups',
      (tester, ctx) async {
    await mount(tester, ctx, enabled: false);
    expect(find.text(IsmChatStrings.joinGroup), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });
}
