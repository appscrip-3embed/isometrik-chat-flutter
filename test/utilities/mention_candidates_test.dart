import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// Who the `@` picker may offer per conversation type
/// ([mentionCandidatesForConversation]): group members in a group, only the
/// opponent in a one-to-one, nobody in a self chat or broadcast, and never
/// the signed-in user.
void main() {
  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  List<String> ids(List<UserDetails> users) =>
      users.map((e) => e.userId).toList();

  group('mentionCandidatesForConversation', () {
    test('one-to-one offers only the opponent', () {
      final candidates = mentionCandidatesForConversation(
        directConversation(),
        const [],
      );
      expect(ids(candidates), [kOpponentId]);
    });

    test('one-to-one ignores loaded group members', () {
      final candidates = mentionCandidatesForConversation(
        directConversation(),
        [me(), user(id: 'user-third', name: 'Third')],
      );
      expect(ids(candidates), [kOpponentId]);
    });

    test('one-to-one without opponent details offers nobody', () {
      final conversation = IsmChatConversationModel(
        conversationId: kDirectConversationId,
        isGroup: false,
        privateOneToOne: true,
      );
      expect(mentionCandidatesForConversation(conversation, const []), isEmpty);
    });

    test('one-to-one whose opponent is the signed-in user offers nobody', () {
      final conversation = IsmChatConversationModel(
        conversationId: kDirectConversationId,
        isGroup: false,
        privateOneToOne: true,
        opponentDetails: me(),
      );
      expect(mentionCandidatesForConversation(conversation, const []), isEmpty);
    });

    test('self chat offers nobody', () {
      expect(
        mentionCandidatesForConversation(selfChatConversation(), [me()]),
        isEmpty,
      );
    });

    test('broadcast offers nobody', () {
      final conversation = IsmChatConversationModel(
        conversationId: 'conv-broadcast',
        isGroup: false,
        customType: IsmChatStrings.broadcast,
        opponentDetails: user(),
      );
      expect(mentionCandidatesForConversation(conversation, const []), isEmpty);
    });

    test('group uses loaded members, else the conversation members', () {
      final loaded = [user(id: 'user-loaded', name: 'Loaded')];
      expect(
        ids(mentionCandidatesForConversation(groupConversation(), loaded)),
        ['user-loaded'],
      );
      expect(
        ids(mentionCandidatesForConversation(groupConversation(), const [])),
        [kMeId, kOpponentId, 'user-third'],
      );
    });

    test('null conversation offers nobody', () {
      expect(mentionCandidatesForConversation(null, [user()]), isEmpty);
    });
  });

  group('one-to-one composer', () {
    final candidates = [user()];

    test('typing @ suggests the opponent', () {
      expect(ids(mentionSuggestionsForComposer('hey @', candidates)!), [
        kOpponentId,
      ]);
    });

    test('typing my own name suggests nobody', () {
      expect(mentionSuggestionsForComposer('hey @Me', candidates), isEmpty);
    });

    test('sending resolves the opponent mention only', () {
      final mentions = resolveComposerMentions(
        'hey @$kOpponentName and @$kMeName',
        mentionCandidatesForConversation(directConversation(), const []),
      );
      expect(mentions.map((e) => e.userId), [kOpponentId]);
    });
  });
}
