import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

void main() {
  chatTestWidgets('message search shows the idle empty state and hint',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    await pumpSdkScreen(tester, child: const IsmChatSearchMessgae());

    expect(find.byType(IsmChatEmptyState), findsOneWidget);
    expect(find.text(IsmChatStrings.noSearch), findsOneWidget);
    expect(find.text(IsmChatStrings.searchMessagesEmptyHint), findsOneWidget);
    expect(find.text(IsmChatStrings.searchMessagesHint), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('message search keeps a host search field theme',
      (tester, ctx) async {
    const hostFill = Color(0xFF123456);
    IsmChatConfig.chatBrightness = Brightness.light;
    IsmChatConfig.chatLightTheme = IsmChatThemeData(
      chatPageTheme: IsmChatPageTheme(
        searchTextFiledTheme:
            const IsmChatTextFiledTheme(backgroundColor: hostFill),
      ),
    );
    try {
      ctx.page.conversation = directConversation();
      await pumpSdkScreen(tester, child: const IsmChatSearchMessgae());

      final field = tester.widget<IsmChatInputField>(
        find.byType(IsmChatInputField),
      );
      expect(field.fillColor, hostFill);
      expect(field.borderRadius, isNull);
    } finally {
      IsmChatConfig.chatLightTheme = IsmChatThemeData.light();
      IsmChatConfig.chatBrightness = null;
    }
  });

  chatTestWidgets('reactions sheet lists reactors with filter pills',
      (tester, ctx) async {
    final conversation = directConversation();
    ctx.page.conversation = conversation;
    final reacted = message(
      reactions: [
        MessageReactionModel(
          emojiKey: IsmChatEmoji.yes.value,
          userIds: const [kMeId, kOpponentId],
        ),
      ],
    );
    // The emoji catalogue is loaded at runtime; seed the one this test uses.
    ctx.page.reactions = [const Emoji('👍', 'Thumbs Up')];
    await pumpSdkScreen(
      tester,
      child: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ImsChatShowUserReaction(
            message: reacted,
            reactionType: IsmChatEmoji.yes.value,
            index: 0,
          ),
        ),
      ),
    );

    expect(find.textContaining(IsmChatStrings.all), findsOneWidget);
    // Own reaction row offers removal.
    expect(find.text(IsmChatStrings.removeReaction), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
