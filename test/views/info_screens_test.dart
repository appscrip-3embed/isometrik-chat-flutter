import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

IsmChatConversationModel _adminGroup() => groupConversation().copyWith(
      usersOwnDetails: IsmChatUserOwnDetails(
        memberId: kMeId,
        isAdmin: true,
        isDeleted: false,
      ),
    );

Future<void> _mountGroupInfo(WidgetTester tester, ChatTestContext ctx) async {
  final conversation = _adminGroup();
  ctx.page
    ..conversation = conversation
    ..groupMembers = conversation.members ?? [];
  await pumpSdkScreen(
    tester,
    child: IsmChatConverstaionInfoView(conversation: conversation),
    size: const Size(400, 1400),
  );
  // initState may refresh details; keep the seeded members on screen.
  ctx.page.groupMembers = conversation.members ?? [];
  await settle(tester);
}

/// Group with me (admin) and [count] - 1 others: `User 01`, `User 02`, ...
Future<void> _mountBigGroup(
  WidgetTester tester,
  ChatTestContext ctx,
  int count,
) async {
  final members = [
    for (var i = count - 1; i > 0; i--)
      user(id: 'u$i', name: 'User ${'$i'.padLeft(2, '0')}'),
    user(id: kMeId, name: kMeName, isAdmin: true),
  ];
  _serveMembers(ctx, count);
  final conversation =
      _adminGroup().copyWith(members: members, membersCount: count);
  ctx.page
    ..conversation = conversation
    ..groupMembers = members;
  await pumpSdkScreen(
    tester,
    child: IsmChatConverstaionInfoView(conversation: conversation),
    size: const Size(400, 2000),
  );
  ctx.page
    ..conversation = conversation
    ..groupMembers = members;
  await settle(tester);
}

List<UserDetails> _people(int count) => [
      user(id: kMeId, name: kMeName, isAdmin: true),
      for (var i = 1; i < count; i++)
        user(id: 'u$i', name: 'User ${'$i'.padLeft(2, '0')}'),
    ];

/// The members API: names only, one page at a time, 404 when a page is empty.
void _serveMembers(ChatTestContext ctx, int count) =>
    ctx.api.onDynamic('GET', '/conversation/members', (request) {
      final query = request.url.queryParameters;
      final search = RegExp(query['searchTag'] ?? '', caseSensitive: false);
      final page = _people(count)
          .where((m) => search.hasMatch(m.userName))
          .skip(int.parse(query['skip']!))
          .take(int.parse(query['limit']!))
          .toList();
      return page.isEmpty
          ? const FakeResponse('{"errorCode":1}', status: 404)
          : FakeResponse.json({
              'membersCount': count,
              'conversationMembers': [
                for (final m in page)
                  {
                    'userId': m.userId,
                    'userName': m.userName,
                    'userIdentifier': m.userIdentifier,
                    'userProfileImageUrl': '',
                    'isAdmin': m.isAdmin,
                  },
              ],
            });
    });

/// The full list, with [known] of [total] members loaded with the group.
Future<void> _mountMembersList(
  WidgetTester tester,
  ChatTestContext ctx, {
  required int known,
  required int total,
  bool fail = false,
}) async {
  if (fail) {
    ctx.api.on(
      'GET',
      '/conversation/members',
      const FakeResponse('{}', status: 503),
    );
  } else {
    _serveMembers(ctx, total);
  }
  ctx.page
    ..conversation = _adminGroup().copyWith(membersCount: total)
    ..groupMembers = _people(known);
  await pumpSdkScreen(
    tester,
    child: const IsmChatGroupMembersView(),
    size: const Size(400, 800),
  );
  await settle(tester, rounds: 4);
}

/// Types [text] and waits for the search to run.
Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  await tester.pump(const Duration(milliseconds: 350));
  await settle(tester, rounds: 4);
}

final _rows = find.byType(IsmChatGroupMemberRow);

List<String> _rowIds(WidgetTester tester) => tester
    .widgetList<IsmChatGroupMemberRow>(_rows)
    .map((r) => r.member.userId)
    .toList();

void main() {
  chatTestWidgets('group info: 10 members show without "See all"',
      (tester, ctx) async {
    await _mountBigGroup(tester, ctx, 10);

    expect(_rows, findsNWidgets(10));
    expect(find.text(IsmChatStrings.seeAll), findsNothing);
  });

  chatTestWidgets('group info: first 10 of 12, "See all" opens the full list',
      (tester, ctx) async {
    await _mountBigGroup(tester, ctx, 12);

    expect(_rowIds(tester), [kMeId, for (var i = 1; i < 10; i++) 'u$i']);
    await tester.tap(find.text(IsmChatStrings.seeAll));
    await settle(tester, rounds: 4);

    expect(find.byType(IsmChatGroupMembersView), findsOneWidget);
    expect(_rows, findsNWidgets(12));
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('members list: a fully loaded group is searched at once',
      (tester, ctx) async {
    await _mountBigGroup(tester, ctx, 12);
    await tester.tap(find.byTooltip(IsmChatStrings.searchMembers));
    await settle(tester, rounds: 4);

    final field = find.byType(EditableText);
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    // One frame, no wait for the server.
    await tester.enterText(field, 'user 07');
    await tester.pump();
    expect(_rowIds(tester), ['u7']);
    await tester.enterText(field, 'nobody');
    await tester.pump();
    expect(find.text(IsmChatStrings.noMembersFound), findsOneWidget);
    await tester.enterText(field, '');
    await tester.pump();
    expect(_rows, findsNWidgets(12));
    await tester.pump(const Duration(seconds: 1));
    expect(ctx.api.requestsTo('/conversation/members'), hasLength(1));
    expect(ctx.page.groupMembers, hasLength(12));
  });

  chatTestWidgets(
      'members list: a big group shows loaded matches, then the server\'s',
      (tester, ctx) async {
    await _mountMembersList(tester, ctx, known: 12, total: 45);
    final field = find.byType(EditableText);

    // u4 is loaded, u40 to u44 are not.
    await tester.enterText(field, '4');
    await tester.pump();
    expect(_rowIds(tester), ['u4', 'u14']);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(IsmChatStrings.noMembersFound), findsNothing);
    await _search(tester, 'user 4');
    expect(_rowIds(tester), ['u40', 'u41', 'u42', 'u43', 'u44']);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      ctx.api.requestsTo('/conversation/members').last.url.queryParameters,
      containsPair('searchTag', 'user 4'),
    );
    // Typing on before the pause sent only the final text.
    expect(ctx.api.requestsTo('/conversation/members'), hasLength(2));

    await _search(tester, 'nobody');
    expect(find.text(IsmChatStrings.noMembersFound), findsOneWidget);
    await tester.enterText(field, '');
    await tester.pump();
    expect(_rowIds(tester).first, kMeId);
  });

  chatTestWidgets('members list: a failed search keeps loaded matches',
      (tester, ctx) async {
    await _mountMembersList(tester, ctx, known: 12, total: 45);
    ctx.api.on(
      'GET',
      '/conversation/members',
      const FakeResponse('{}', status: 503),
    );
    await _search(tester, '4');
    expect(_rowIds(tester), ['u4', 'u14']);
    expect(find.text(IsmChatStrings.membersLoadFailed), findsOneWidget);

    _serveMembers(ctx, 45);
    await tester.tap(find.text(IsmChatStrings.tryAgain));
    await settle(tester, rounds: 4);
    expect(_rowIds(tester), contains('u44'));
  });

  chatTestWidgets('members list: loads pages of 20 while scrolling',
      (tester, ctx) async {
    // The group details hold 12 of 45 members.
    await _mountMembersList(tester, ctx, known: 12, total: 45);
    expect(_rowIds(tester).first, kMeId);
    List<String?> skips() => ctx.api
        .requestsTo('/conversation/members')
        .map((r) => r.url.queryParameters['skip'])
        .toList();
    expect(skips(), ['0']);

    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await settle(tester, rounds: 3);
    }
    expect(_rowIds(tester).last, 'u44');
    expect(skips(), ['0', '20', '40']);
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('members list: a failure shows a retry, not an empty group',
      (tester, ctx) async {
    await _mountMembersList(tester, ctx, known: 12, total: 12, fail: true);
    expect(find.text(IsmChatStrings.membersLoadFailed), findsOneWidget);
    expect(find.text(IsmChatStrings.noMembersFound), findsNothing);

    _serveMembers(ctx, 12);
    await tester.tap(find.text(IsmChatStrings.tryAgain));
    await settle(tester, rounds: 4);
    expect(_rows, findsWidgets);
    expect(find.text(IsmChatStrings.membersLoadFailed), findsNothing);
  });

  chatTestWidgets(
      'members list: follows role changes, removals and new members',
      (tester, ctx) async {
    await _mountMembersList(tester, ctx, known: 5, total: 8);
    bool isAdmin(String id) => tester
        .widgetList<IsmChatGroupMemberRow>(_rows)
        .firstWhere((r) => r.member.userId == id)
        .member
        .isAdmin;

    // u7 is not among the members loaded with the group.
    ctx.page.groupMemberChanges.add((memberId: 'u7', isAdmin: true));
    ctx.page.groupMembers = [
      for (final m in ctx.page.groupMembers)
        m.userId == 'u2' ? m.copyWith(isAdmin: true) : m,
    ];
    await settle(tester);
    expect(isAdmin('u7'), isTrue);
    expect(isAdmin('u2'), isTrue);

    ctx.page.groupMemberChanges.add((memberId: 'u7', isAdmin: null));
    ctx.page.groupMembers =
        ctx.page.groupMembers.where((m) => m.userId != 'u2').toList();
    await settle(tester);
    expect(_rowIds(tester), isNot(contains('u7')));
    expect(_rowIds(tester), isNot(contains('u2')));

    ctx.page.groupMembers = [
      ...ctx.page.groupMembers,
      user(id: 'new', name: 'New'),
    ];
    await settle(tester);
    expect(_rowIds(tester), contains('new'));
  });

  chatTestWidgets('members list: Message closes the list and group info',
      (tester, ctx) async {
    // The chat page is the first route; group info and the list sit above it.
    await _mountBigGroup(tester, ctx, 12);
    final conversation = ctx.page.conversation;
    await pumpSdkScreen(tester, child: const Scaffold(body: Text('chat')));
    unawaited(IsmChatRoute.goToRoute<void>(
      IsmChatConverstaionInfoView(conversation: conversation),
    ));
    await settle(tester, rounds: 4);
    unawaited(IsmChatRoute.goToRoute<void>(const IsmChatGroupMembersView()));
    await settle(tester, rounds: 4);

    await tester.tap(find.text('User 01').first);
    await settle(tester, rounds: 4);
    await tester.tap(find.text(IsmChatStrings.message));
    await settle(tester, rounds: 6);

    expect(find.byType(IsmChatGroupMembersView), findsNothing);
    expect(find.byType(IsmChatConverstaionInfoView), findsNothing);
    expect(find.text('chat'), findsOneWidget);
  });

  chatTestWidgets('group info: header, participants card and actions',
      (tester, ctx) async {
    await _mountGroupInfo(tester, ctx);

    expect(find.text('Test Group'), findsOneWidget);
    expect(
      find.textContaining('${IsmChatStrings.groupLabel} · 3'),
      findsOneWidget,
    );
    expect(find.text(IsmChatStrings.muteNotifications), findsOneWidget);
    // Search is an icon in the participants header, not a row in the card.
    expect(find.byTooltip(IsmChatStrings.searchMembers), findsOneWidget);
    expect(find.byType(IsmChatInputField), findsNothing);
    // Admins get an "Add participants" row inside the participants card.
    expect(find.text(IsmChatStrings.addParticioants), findsOneWidget);
    expect(find.text(IsmChatStrings.you), findsOneWidget);
    expect(find.text(IsmChatStrings.admin), findsWidgets);
    expect(find.text(IsmChatStrings.exitGroup), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('group info: app section sits below the participants',
      (tester, ctx) async {
    final previous = IsmChatProperties.chatPageProperties;
    addTearDown(() => IsmChatProperties.chatPageProperties = previous);
    final saved = IsmChatProperties.chatPageProperties;
    addTearDown(() => IsmChatProperties.chatPageProperties = saved);
    IsmChatProperties.chatPageProperties = IsmChatPageProperties(
      groupInfoSectionBuilder: (_, conversation) =>
          Text('section ${conversation.conversationId}'),
    );
    await _mountGroupInfo(tester, ctx);

    final section = find.text('section ${_adminGroup().conversationId}');
    final top = tester.getTopLeft(section).dy;
    expect(
      top,
      greaterThan(tester.getTopLeft(find.text(IsmChatStrings.you)).dy),
    );
    expect(
      top,
      lessThan(tester.getTopLeft(find.text(IsmChatStrings.clearChat)).dy),
    );
  });

  Future<void> mountGroupType(
    WidgetTester tester,
    ChatTestContext ctx, {
    bool enabled = true,
    bool admin = true,
    double textScale = 1,
    double width = 400,
  }) async {
    final saved = IsmChatProperties.chatPageProperties;
    addTearDown(() => IsmChatProperties.chatPageProperties = saved);
    IsmChatProperties.chatPageProperties = IsmChatPageProperties(
      features: [if (enabled) IsmChatFeature.publicGroups],
    );
    final group = _adminGroup();
    final conversation = group.copyWith(
      conversationType: IsmChatConversationType.public,
      usersOwnDetails: IsmChatUserOwnDetails(
        memberId: kMeId,
        isAdmin: admin,
        isDeleted: false,
      ),
    );
    ctx.page.conversation = conversation;
    ctx.conversations.conversations = [conversation];
    await pumpSdkScreen(
      tester,
      child: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: IsmChatConverstaionInfoView(conversation: conversation),
      ),
      size: Size(width, 1400),
    );
  }

  /// The details request sent on opening answers late, with the old type.
  void serveLateDetails(ChatTestContext ctx) => ctx.api.on(
        'GET',
        '/chat/conversation/details',
        FakeResponse.json(
          {
            'conversationDetails': {
              'conversationId': kGroupConversationId,
              'conversationTitle': 'Late reply',
              'isGroup': true,
              'conversationType': 1,
              'usersOwnDetails': {
                'memberId': kMeId,
                'isAdmin': true,
                'isDeleted': false,
              },
            },
          },
          delay: const Duration(seconds: 3),
        ),
      );

  Future<void> tapAndConfirm(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text(label).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  chatTestWidgets('group type: a switch shows at once and stays',
      (tester, ctx) async {
    serveLateDetails(ctx);
    ctx.api.on('PATCH', '/chat/conversation/type', const FakeResponse('{}'));
    await mountGroupType(tester, ctx);
    expect(find.textContaining(IsmChatStrings.groupTypePublic), findsOneWidget);

    await tapAndConfirm(tester, IsmChatStrings.makePrivate);
    expect(
      jsonDecode(ctx.api.requestsTo('/conversation/type').single.body),
      {'conversationId': kGroupConversationId, 'conversationType': 0},
    );
    expect(find.text('Late reply'), findsNothing);
    expect(find.text(IsmChatStrings.makePublic), findsOneWidget);
    expect(find.text(IsmChatStrings.makePrivate), findsNothing);
    expect(
      ctx.conversations.conversations.single.conversationType,
      IsmChatConversationType.private,
    );

    await tester.pump(const Duration(seconds: 6));
    await settle(tester, rounds: 4);
    expect(find.text('Late reply'), findsWidgets);
    expect(find.text(IsmChatStrings.makePublic), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('group type: the row stays in place while saving',
      (tester, ctx) async {
    serveLateDetails(ctx);
    ctx.api.on(
      'PATCH',
      '/chat/conversation/type',
      const FakeResponse('{}', delay: Duration(seconds: 2)),
    );
    // Wide enough for the test font to fit each text on one line.
    await mountGroupType(tester, ctx, width: 640);
    final card = find.byType(IsmChatGroupTypeCard);
    final button = find.descendant(
      of: card,
      matching: find.byType(FilledButton),
    );
    final before = tester.getRect(button);
    final cardBefore = tester.getRect(card);

    await tapAndConfirm(tester, IsmChatStrings.makePrivate);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(tester.getRect(button), before);
    expect(
      find.descendant(
        of: card,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsNothing,
    );

    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 100));
    // Halfway the fade: nothing around the row has moved.
    expect(tester.getRect(card), cardBefore);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(IsmChatStrings.makePublic), findsOneWidget);
    expect(find.text(IsmChatStrings.makePrivate), findsNothing);
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    expect(tester.getRect(card), cardBefore);
    await tester.pump(const Duration(seconds: 6));
  });

  chatTestWidgets('group type: a failed switch keeps the old type',
      (tester, ctx) async {
    serveLateDetails(ctx);
    ctx.api.on(
      'PATCH',
      '/chat/conversation/type',
      const FakeResponse('{}', status: 503),
    );
    await mountGroupType(tester, ctx);
    await tapAndConfirm(tester, IsmChatStrings.makePrivate);
    expect(ctx.api.requestsTo('/conversation/type'), hasLength(1));
    expect(find.text(IsmChatStrings.makePrivate), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  chatTestWidgets('group type: members see it but cannot switch it',
      (tester, ctx) async {
    serveLateDetails(ctx);
    await mountGroupType(tester, ctx, admin: false);
    expect(find.text(IsmChatStrings.makePrivate), findsNothing);
    await tester.tap(find.byTooltip(IsmChatStrings.groupTypeAbout));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(IsmChatStrings.groupTypePublicInfo), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  chatTestWidgets('group type: hidden unless the app adds the feature',
      (tester, ctx) async {
    serveLateDetails(ctx);
    await mountGroupType(tester, ctx, enabled: false);
    expect(find.byType(IsmChatGroupTypeCard), findsNothing);
    expect(
      ismChatDefaultPageFeatures,
      isNot(contains(IsmChatFeature.publicGroups)),
    );
    await tester.pump(const Duration(seconds: 6));
  });

  chatTestWidgets('group type: large text moves the button below',
      (tester, ctx) async {
    serveLateDetails(ctx);
    await mountGroupType(tester, ctx, textScale: 2);
    final label = tester.getRect(find.byTooltip(IsmChatStrings.groupTypeAbout));
    final button = tester.getRect(find.text(IsmChatStrings.makePrivate));
    expect(button.top, greaterThan(label.bottom - 1));
    await tester.pump(const Duration(seconds: 6));
  });

  chatTestWidgets('group info: exit row uses the destructive colour',
      (tester, ctx) async {
    await _mountGroupInfo(tester, ctx);

    final exit = tester.widget<Text>(find.text(IsmChatStrings.exitGroup));
    final theme = IsmChatGroupInfoTheme.light();
    expect(exit.style?.color, theme.destructiveColor);
  });

  chatTestWidgets('1:1 info shows clear / delete / block actions',
      (tester, ctx) async {
    final conversation = directConversation();
    ctx.page.conversation = conversation;
    await pumpSdkScreen(
      tester,
      child: IsmChatConverstaionInfoView(conversation: conversation),
      size: const Size(400, 1200),
    );

    expect(find.text(IsmChatStrings.clearChat), findsOneWidget);
    expect(find.text(IsmChatStrings.deleteChat), findsOneWidget);
    expect(find.textContaining(IsmChatStrings.block), findsWidgets);
    expect(find.text(IsmChatStrings.participants), findsNothing);
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('contact info: header, quick message action and block',
      (tester, ctx) async {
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

    expect(find.byType(IsmChatInfoHeader), findsOneWidget);
    expect(find.text(IsmChatStrings.message), findsOneWidget);
    expect(find.text(IsmChatStrings.mediaLinksAndDocs), findsOneWidget);
    expect(find.textContaining(IsmChatStrings.block), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('shared contact: localized SMS / Call / Add actions',
      (tester, ctx) async {
    await pumpSdkScreen(
      tester,
      child: IsmChatContactsInfoView(
        contacts: [
          IsmChatContactMetaDatModel(
            contactName: 'Jane Cooper',
            contactIdentifier: '+15550100',
          ),
        ],
      ),
    );

    expect(find.text('Jane Cooper'), findsOneWidget);
    expect(find.text(IsmChatStrings.sms), findsOneWidget);
    expect(find.text(IsmChatStrings.call), findsOneWidget);
    expect(find.text(IsmChatStrings.add), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('admin dialog uses localized actions', (tester, ctx) async {
    ctx.page.conversation = _adminGroup();
    await pumpSdkScreen(
      tester,
      child: Builder(
        builder: (context) => Scaffold(
          body: IsmChatGroupAdminDialog(user: user(), groupName: 'Test Group'),
        ),
      ),
    );

    expect(find.text(IsmChatStrings.viewInfo), findsOneWidget);
    expect(find.text(IsmChatStrings.makeAdmin), findsOneWidget);
    expect(find.text(IsmChatStrings.removeFromGroup), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
