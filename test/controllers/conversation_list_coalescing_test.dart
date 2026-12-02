import 'package:flutter_test/flutter_test.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// About 20 MQTT handlers reload the chat list. Bursts must collapse into at
/// most one extra run, and callers must still end up with fresh data.
void main() {
  chatTestWidgets('concurrent DB reloads finish with the latest rows',
      (tester, ctx) async {
    await tester.runAsync(() async {
      await ctx.db!.saveConversation(conversation: directConversation());
      final first = ctx.conversations.getConversationsFromDB();
      // Saved while the first reload is running: the trailing run must pick
      // it up for every caller that joined.
      await ctx.db!.saveConversation(conversation: groupConversation());
      final joined = [
        for (var i = 0; i < 5; i++) ctx.conversations.getConversationsFromDB(),
      ];
      await Future.wait([first, ...joined]);
    });
    expect(
      ctx.conversations.conversations.map((c) => c.conversationId),
      containsAll([kDirectConversationId, kGroupConversationId]),
    );
  });

  chatTestWidgets('a burst of internal list syncs makes at most two requests',
      (tester, ctx) async {
    final before = ctx.api.requestsTo('/chat/conversations').length;
    await tester.runAsync(() async {
      await Future.wait([
        for (var i = 0; i < 8; i++) ctx.conversations.getChatConversations(),
      ]);
    });
    final made = ctx.api.requestsTo('/chat/conversations').length - before;
    expect(made, inInclusiveRange(1, 2));
  }, setUpApi: (api) => api.registerSendDefaults());
}
