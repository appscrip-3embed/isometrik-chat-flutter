import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

void main() {
  chatTestWidgets('IsmChatConversations shows conversation titles from controller',
      (tester, ctx) async {
    seedConversationListForUi(ctx.conversations);
    await pumpSdkScreen(
      tester,
      child: const IsmChatConversations(),
    );
    await pumpUntil(
      tester,
      () => find.textContaining(kOpponentName).evaluate().isNotEmpty,
    );
    expect(find.text('Group UI Test'), findsOneWidget);
  }, setUpApi: (api) {
    api.registerSendDefaults();
    registerConversationListApi(api);
  });

  chatTestWidgets('IsmChatConversationList renders seeded rows', (tester, ctx) async {
    seedConversationListForUi(ctx.conversations);
    await pumpSdkScreen(
      tester,
      child: const Scaffold(
        body: IsmChatConversationList(),
      ),
    );
    await pumpUntil(
      tester,
      () => find.byType(IsmChatConversationCard).evaluate().length >= 2,
    );
    expect(find.byType(IsmChatConversationCard), findsNWidgets(2));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a chat moving to the top keeps its row state',
      (tester, ctx) async {
    seedConversationListForUi(ctx.conversations);
    await pumpSdkScreen(
      tester,
      child: const Scaffold(
        body: IsmChatConversationList(),
      ),
    );
    await pumpUntil(
      tester,
      () => find.byType(IsmChatConversationCard).evaluate().length >= 2,
    );
    final rows = List.of(ctx.conversations.conversations);
    final movingId = rows.last.conversationId!;
    // The row pushed down to index 1 sits at child index 2 (separators are
    // children too); a wrong mapping recreates it.
    final shiftedId = rows.first.conversationId!;
    State<StatefulWidget> stateOf(String id) => tester.state(
          find.descendant(
            of: find.byKey(ValueKey<String>(id)),
            matching: find.byWidgetPredicate((w) => w is StatefulWidget),
          ).first,
        );
    final before = stateOf(movingId);
    final shiftedBefore = stateOf(shiftedId);

    // New message in the last chat: it moves to the top of the list.
    ctx.conversations.conversations = [rows.last, ...rows.take(rows.length - 1)];
    await settle(tester);

    expect(identical(stateOf(movingId), before), isTrue);
    expect(identical(stateOf(shiftedId), shiftedBefore), isTrue);
  }, setUpApi: (api) => api.registerSendDefaults());
}
