import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import 'helpers/fixtures.dart';
import 'helpers/test_bootstrap.dart';

/// Chat header subtitle for groups: "You" first, at most three names, then
/// "and others".
void main() {
  setUp(configureChatSdk);

  String subtitle(List<UserDetails> members) =>
      IsmChatPageHeader.groupMembersSubtitle(members, myUserId: kMeId);

  test('lists everyone with You first when there are three or fewer', () {
    expect(
      subtitle(
          [user(id: 'a', name: 'Rasika'), me(), user(id: 'b', name: 'Mahi')]),
      '${IsmChatStrings.you}, Rasika, Mahi',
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
          '${IsmChatStrings.you}, Rasika, Mahi'),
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
      '${IsmChatStrings.you}, Rasika B, Mahi',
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
}
