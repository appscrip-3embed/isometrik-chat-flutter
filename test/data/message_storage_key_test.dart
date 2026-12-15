import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// Messages are stored under their send time in milliseconds. Two different
/// messages sent in the same millisecond must both survive.
void main() {
  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  Map<String, IsmChatMessageModel> merge(
    Map<String, IsmChatMessageModel> into,
    IsmChatMessageModel message,
  ) =>
      IsmChatDBWrapper.mergeCallMessageIntoMap(into, message);

  test('two messages sent in the same millisecond both keep a row', () {
    var stored = <String, IsmChatMessageModel>{};
    stored = merge(
      stored,
      message(sentAt: 5, messageId: 'a', sentByMe: false, body: 'first'),
    );
    stored = merge(
      stored,
      message(sentAt: 5, messageId: 'b', sentByMe: false, body: 'second'),
    );
    expect(stored.keys, unorderedEquals(['5', '5:b']));
    expect(
      stored.values.map((m) => m.body),
      unorderedEquals(['first', 'second']),
    );
  });

  test('a message replaces its own row, under whichever key it has', () {
    var stored = <String, IsmChatMessageModel>{};
    stored = merge(stored, message(sentAt: 5, messageId: 'a', sentByMe: false));
    stored = merge(stored, message(sentAt: 5, messageId: 'b', sentByMe: false));
    stored = merge(
      stored,
      message(sentAt: 5, messageId: 'b', sentByMe: false, body: 'edited b'),
    );
    stored = merge(
      stored,
      message(sentAt: 5, messageId: 'a', sentByMe: false, body: 'edited a'),
    );
    expect(stored, hasLength(2));
    expect(stored['5']?.body, 'edited a');
    expect(stored['5:b']?.body, 'edited b');
  });

  test('the pending copy (no id yet) becomes the sent message', () {
    final stored = {'7': message(sentAt: 7, messageId: '')};
    final sent = message(sentAt: 7, messageId: 'server-id');
    expect(IsmChatDBWrapper.storageKeyFor(stored, sent), '7');
  });

  test("someone else's message does not replace my pending copy", () {
    final stored = {'7': message(sentAt: 7, messageId: '')};
    final theirs = message(sentAt: 7, messageId: 'theirs', sentByMe: false);
    expect(IsmChatDBWrapper.storageKeyFor(stored, theirs), '7:theirs');
  });

  test('a message without an id keeps the plain key', () {
    final stored = {'7': message(sentAt: 7, messageId: 'other')};
    expect(
      IsmChatDBWrapper.storageKeyFor(stored, message(sentAt: 7, messageId: '')),
      '7',
    );
  });

  test('saveMessage keeps both colliding messages in the database', () async {
    configureChatSdk(useDatabase: true);
    final db = await openTestDatabase();
    await db.saveConversation(conversation: directConversation());
    await db.saveMessage(message(sentAt: 9, messageId: 'a', sentByMe: false));
    await db.saveMessage(message(sentAt: 9, messageId: 'b', sentByMe: false));
    // Saving one of them again updates it in place.
    await db.saveMessage(
      message(sentAt: 9, messageId: 'b', sentByMe: false, body: 'again'),
    );
    final stored = await db.getMessage(kDirectConversationId);
    expect(
      stored?.values.map((m) => m.messageId),
      unorderedEquals(['a', 'b']),
    );
    expect(
      stored?.values.firstWhere((m) => m.messageId == 'b').body,
      'again',
    );
  });
}
