import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// Plain Text (code block) messages sent by the web composer: wire mapping,
/// list / reply previews, bubble, and the full viewer.
void main() {
  const block = "curl 'https://example.com' \\\n-X 'DELETE' \\\n-H 'A: b'\n";

  group('wire mapping', () {
    setUp(configureChatSdk);
    tearDown(resetChatSdk);

    test('"Plain Text" and the enum name both parse; value is "Plain Text"',
        () {
      expect(IsmChatCustomMessageType.fromString('Plain Text'),
          IsmChatCustomMessageType.plainText);
      // Forward flow sends `customType.name`.
      expect(IsmChatCustomMessageType.fromString('plainText'),
          IsmChatCustomMessageType.plainText);
      expect(IsmChatCustomMessageType.plainText.value, 'Plain Text');
    });

    test('API message keeps the block in body and caption in metaData', () {
      final json = messageJson(body: block, customType: 'Plain Text')
        ..['metaData'] = {'captionMessage': 'see this'};
      final model = IsmChatMessageModel.fromMap(json);
      expect(model.customType, IsmChatCustomMessageType.plainText);
      expect(model.body, block);
      expect(model.plainTextCaption, 'see this');
      expect(model.plainTextLineCount, 3);
    });

    test('line count ignores trailing newlines and handles CRLF', () {
      expect(message(body: '').plainTextLineCount, 0);
      expect(message(body: 'one').plainTextLineCount, 1);
      expect(message(body: 'a\r\nb\r\n\r\n').plainTextLineCount, 2);
      expect(IsmChatPlainTextView.linesOf('a\r\nb\n\n'), ['a', 'b']);
    });

    test('list preview is "Plain Text · N lines", never the raw block', () {
      LastMessageDetails details({
        required IsmChatCustomMessageType type,
        IsmChatMetaData? metaData,
      }) =>
          LastMessageDetails(
            showInConversation: true,
            sentAt: 1,
            senderName: kOpponentName,
            senderId: kOpponentId,
            messageType: 0,
            messageId: 'm1',
            conversationId: kDirectConversationId,
            body: block,
            sentByMe: false,
            customType: type,
            metaData: metaData,
          );

      expect(
        details(type: IsmChatCustomMessageType.plainText).messageBody,
        'Plain Text · 3 lines',
      );
      expect(
        details(
          type: IsmChatCustomMessageType.plainText,
          metaData: IsmChatMetaData(caption: 'look'),
        ).messageBody,
        'Plain Text · 3 lines',
      );
      expect(
        details(
          type: IsmChatCustomMessageType.reply,
          metaData: IsmChatMetaData(
            replyMessage: IsmChatReplyMessageModel(
              forMessageType: IsmChatCustomMessageType.plainText,
            ),
          ),
        ).messageBody,
        'Plain Text · 3 lines',
      );
    });
  });

  chatTestWidgets('bubble shows line count and opens the viewer',
      (tester, ctx) async {
    await mountChatPageForUi(tester, ctx);
    seedChatPageForUi(
      ctx.page,
      conversations: ctx.conversations,
      messages: [
        message(
          body: block,
          customType: IsmChatCustomMessageType.plainText,
          sentByMe: false,
        ),
      ],
    );
    await tester.pump();

    expect(find.byType(IsmChatPlainTextMessage), findsOneWidget);
    expect(find.text(IsmChatStrings.plainTextLineCount(3)), findsOneWidget);
    // The block itself is not drawn in the chat list.
    expect(find.textContaining('example.com'), findsNothing);

    await tester.tap(find.byType(IsmChatPlainTextMessage));
    await settle(tester);

    expect(find.byType(IsmChatPlainTextView), findsOneWidget);
    expect(find.text("-X 'DELETE' \\"), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
  }, setUpApi: (api) => api.registerSendDefaults());
}
