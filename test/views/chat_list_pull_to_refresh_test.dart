import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// Pull-to-refresh on the chat list: a short pull, no loader, and the list
/// is free again while the sync is still in flight.
void main() {
  /// Slow enough that the list must settle before the API answers.
  const apiDelay = Duration(seconds: 3);

  /// First-page list requests (refreshes); load-more pages use skip > 0.
  List<RecordedRequest> listRequests(FakeChatApi api) => api
      .requestsForPath('/chat/conversations', method: 'GET')
      .where((r) => r.url.queryParameters['skip'] == '0')
      .toList();

  double firstRowTop(WidgetTester tester) =>
      tester.getTopLeft(find.byType(IsmChatConversationCard).first).dy;

  /// Drags the list down by [distance] in small steps; returns the furthest
  /// the first row moved.
  Future<double> pull(WidgetTester tester, double distance) async {
    final restTop = firstRowTop(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(IsmChatConversationList)),
    );
    var furthest = 0.0;
    const steps = 20;
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(Offset(0, distance / steps));
      await tester.pump(const Duration(milliseconds: 16));
      final moved = firstRowTop(tester) - restTop;
      if (moved > furthest) furthest = moved;
    }
    await gesture.up();
    return furthest;
  }

  Future<void> pumpFrames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> mountList(WidgetTester tester, ChatTestContext ctx) async {
    final rows = [
      directConversation(),
      groupConversation(title: 'Group UI Test'),
    ];
    // Stored too: every sync reloads the list from the database.
    await tester.runAsync(() async {
      for (final row in rows) {
        await ctx.db!.saveConversation(conversation: row);
      }
    });
    seedConversationListForUi(ctx.conversations, items: rows);
    await pumpSdkScreen(
      tester,
      child: const Scaffold(body: IsmChatConversationList()),
    );
    await pumpUntil(
      tester,
      () => find.byType(IsmChatConversationCard).evaluate().length >= 2,
    );
    // Slow first page (the refresh); later pages answer at once.
    ctx.api.onDynamic(
      'GET',
      '/chat/conversations?',
      (request) => request.url.queryParameters['skip'] == '0'
          ? FakeResponse.json(
              {
                'conversations': [
                  conversationJson(),
                  conversationJson(
                    conversationId: 'c2',
                    isGroup: true,
                    title: 'Group UI Test',
                  ),
                ],
              },
              delay: apiDelay,
            )
          : FakeResponse.json({'conversations': <Object>[]}),
    );
  }

  chatTestWidgets(
      'pull is short, shows no loader, and the list is back before the API '
      'answers', (tester, ctx) async {
    await mountList(tester, ctx);
    final restTop = firstRowTop(tester);
    final before = listRequests(ctx.api).length;

    // A long drag: the list may only stretch a little.
    final furthest = await pull(tester, 400);
    expect(furthest, greaterThan(0));
    // Capped near 40 (the package clamps within a pixel); it was 60.
    expect(furthest, lessThanOrEqualTo(42));

    // Well under the API delay.
    await pumpFrames(tester, 40);

    expect(listRequests(ctx.api).length, before + 1,
        reason: 'the pull fires one refresh');
    expect(firstRowTop(tester), moreOrLessEquals(restTop, epsilon: 0.5),
        reason: 'the list springs back while the API is still pending');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(IsmChatLoadingDialog), findsNothing);

    // Pulling again while that refresh runs joins it.
    await pull(tester, 400);
    await pumpFrames(tester, 40);
    expect(listRequests(ctx.api).length, before + 1);

    // Let the pending call finish before teardown.
    await tester.pump(apiDelay);
    await settle(tester);
    expect(find.byType(IsmChatConversationCard), findsWidgets);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('a short drag does not refresh', (tester, ctx) async {
    await mountList(tester, ctx);
    final before = listRequests(ctx.api).length;

    // Drag ~40px with ~0.5 friction stretches the list ~20px: below trigger.
    await pull(tester, 40);
    await pumpFrames(tester, 40);

    expect(listRequests(ctx.api).length, before);
    await settle(tester);
  }, setUpApi: (api) => api.registerSendDefaults());
}
