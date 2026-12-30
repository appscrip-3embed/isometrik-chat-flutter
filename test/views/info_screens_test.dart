import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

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

void main() {
  chatTestWidgets('group info: header, participants card and actions',
      (tester, ctx) async {
    await _mountGroupInfo(tester, ctx);

    expect(find.text('Test Group'), findsOneWidget);
    expect(
      find.textContaining('${IsmChatStrings.groupLabel} · 3'),
      findsOneWidget,
    );
    expect(find.text(IsmChatStrings.muteNotifications), findsOneWidget);
    expect(find.text(IsmChatStrings.searchParticipantsHint), findsOneWidget);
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
