import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import 'helpers/fixtures.dart';
import 'helpers/test_bootstrap.dart';

/// Chat header subtitle for groups: "You" first, at most three names, then
/// "and others".
void main() {
  setUp(configureChatSdk);

  String subtitle(List<UserDetails> members, {int? membersCount}) =>
      IsmChatPageHeader.groupMembersSubtitle(
        members,
        myUserId: kMeId,
        membersCount: membersCount,
      );

  test('lists everyone, You first then A–Z, when there are three or fewer', () {
    expect(
      subtitle(
          [user(id: 'a', name: 'Rasika'), me(), user(id: 'b', name: 'Mahi')]),
      '${IsmChatStrings.you}, Mahi, Rasika',
    );
  });

  test('shows three names and "and others" past three members', () {
    expect(
      subtitle([
        user(id: 'a', name: 'Rasika'),
        user(id: 'b', name: 'Mahi'),
        me(),
        user(id: 'c', name: 'Asha'),
      ]),
      IsmChatStrings.groupMembersAndOthers(
          '${IsmChatStrings.you}, Asha, Mahi'),
    );
    expect(
      IsmChatStrings.groupMembersAndOthers('You, Rasika, Mahi'),
      'You, Rasika, Mahi and others',
    );
  });

  test('shows full names, not just the first name', () {
    expect(
      subtitle([
        me(),
        user(id: 'a', name: 'rasika_b', firstName: 'Rasika', lastName: 'B'),
        user(id: 'b', name: 'mahi', firstName: 'Mahi'),
      ]),
      '${IsmChatStrings.you}, Mahi, Rasika B',
    );
  });

  test('uses full names kept in customMetaData', () {
    final member = UserDetails(
      userProfileImageUrl: '',
      userName: 'rasika_b',
      userIdentifier: 'rasika@test.com',
      userId: 'a',
      metaData: IsmChatMetaData(
        customMetaData: {'firstName': 'Rasika', 'lastName': 'Bharati'},
      ),
    );
    expect(subtitle([me(), member]), '${IsmChatStrings.you}, Rasika Bharati');
  });

  test('names are sorted, so server order does not change the line', () {
    final a = user(id: 'a', name: 'Asha');
    final m = user(id: 'm', name: 'Mahi');
    final r = user(id: 'r', name: 'Rasika');
    final z = user(id: 'z', name: 'Zoya');
    expect(subtitle([z, r, me(), m, a]), subtitle([a, me(), m, r, z]));
    expect(
      subtitle([z, r, me(), m, a]),
      IsmChatStrings.groupMembersAndOthers('${IsmChatStrings.you}, Asha, Mahi'),
    );
  });

  test('the chat-list preview and the full member list read the same', () {
    // Preview from the chat list: a few members, group size from
    // membersCount. Full list from conversation details a moment later.
    final preview = subtitle(
      [user(id: 'm', name: 'Mahi'), me(), user(id: 'a', name: 'Asha')],
      membersCount: 5,
    );
    final full = subtitle(
      [
        user(id: 'z', name: 'Zoya'),
        user(id: 'm', name: 'Mahi'),
        me(),
        user(id: 'r', name: 'Rasika'),
        user(id: 'a', name: 'Asha'),
      ],
      membersCount: 5,
    );
    expect(preview, full);
  });

  test('a stale membersCount below the list size is ignored', () {
    expect(
      subtitle(
        [me(), user(id: 'a', name: 'Asha'), user(id: 'm', name: 'Mahi')],
        membersCount: 1,
      ),
      '${IsmChatStrings.you}, Asha, Mahi',
    );
  });
}
