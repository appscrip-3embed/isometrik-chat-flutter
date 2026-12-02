import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_bootstrap.dart';

/// `getMessageForStatus` runs on every incoming message. Re-applying the same
/// server status must not append another receipt each time.
void main() {
  chatTestWidgets('repeated status syncs do not duplicate receipts',
      (tester, ctx) async {
    final mine = message(sentAt: 500, messageId: 'mine-1')
      ..deliveredToAll = false
      ..readByAll = false;
    final theirs = message(sentAt: 600, messageId: 'theirs-1', sentByMe: false)
      ..readByAll = false;
    await tester.runAsync(() async {
      await ctx.db!.saveConversation(conversation: directConversation());
      await ctx.db!.saveMessage(mine);
      await ctx.db!.saveMessage(theirs);
    });
    ctx.page.conversation = directConversation();
    ctx.page.messages = [mine, theirs];

    await tester.runAsync(() async {
      await ctx.page.getMessageForStatus();
      // Re-applying the same server status must not add another receipt.
      await ctx.page.getMessageForStatus();
    });

    final stored = await tester.runAsync(
      () => ctx.db!.getConversation(kDirectConversationId),
    );
    final row = stored?.messages?['500'];
    expect(row?.deliveredToAll, isTrue);
    expect(
        row?.deliveredTo?.where((e) => e.userId == kOpponentId), hasLength(1));

    // Only my own unread messages are asked about.
    final statusCalls = ctx.api.requestsTo('/chat/messages/status');
    expect(statusCalls, isNotEmpty);
    expect(
      statusCalls.every(
        (r) => r.url.queryParameters['messageIds'] == 'mine-1',
      ),
      isTrue,
    );
  }, setUpApi: (api) {
    api.on(
      'GET',
      '/chat/messages/status',
      FakeResponse.json({
        'messages': [
          {'messageId': 'mine-1', 'deliveredToAll': true, 'readByAll': false},
        ],
      }),
    );
  });
}
