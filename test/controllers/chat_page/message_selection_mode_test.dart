import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_bootstrap.dart';

AttachmentModel _imageAttachment({required String url}) => AttachmentModel(
      attachmentType: IsmChatMediaType.image,
      mediaUrl: url,
      thumbnailUrl: '$url-thumb',
      stillUrl: '',
      name: 'photo.jpg',
    );

/// WhatsApp-style multi-select: the long-press menu has no "Select" item;
/// Forward / Delete open selection mode with the message pre-selected.
void main() {
  Future<BuildContext> pumpContext(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    return tester.element(find.byType(Scaffold));
  }

  chatTestWidgets('focusMenuList never offers Select Message',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    for (final msg in [message(), message(sentByMe: false)]) {
      expect(
        msg.focusMenuList,
        // ignore: deprecated_member_use_from_same_package
        isNot(contains(IsmChatFocusMenuType.selectMessage)),
      );
    }
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('Forward starts selection in forward mode',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    final msg = message(messageId: 'm-fwd');
    ctx.page.messages = [msg];
    final context = await pumpContext(tester);

    await drive(
      tester,
      () => ctx.page.onMenuItemSelected(
        IsmChatFocusMenuType.forward,
        msg,
        context,
      ),
    );

    expect(ctx.page.isMessageSeleted, isTrue);
    expect(
      ctx.page.messageSelectionAction,
      IsmChatMessageSelectionAction.forward,
    );
    expect(ctx.page.selectedMessage.map((m) => m.messageId), ['m-fwd']);
    expect(ctx.page.canForwardSelection, isTrue);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('Delete starts selection with the whole media grid',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    final photoA = message(
      messageId: 'img-a',
      customType: IsmChatCustomMessageType.image,
      sentAt: 10000,
      attachments: [_imageAttachment(url: 'https://cdn/p1.jpg')],
    );
    final photoB = message(
      messageId: 'img-b',
      customType: IsmChatCustomMessageType.image,
      sentAt: 10500,
      attachments: [_imageAttachment(url: 'https://cdn/p2.jpg')],
    );
    ctx.page.messages = [photoA, photoB];
    final context = await pumpContext(tester);

    await drive(
      tester,
      () => ctx.page.onMenuItemSelected(
        IsmChatFocusMenuType.delete,
        photoA,
        context,
      ),
    );

    expect(ctx.page.isMessageSeleted, isTrue);
    expect(
      ctx.page.messageSelectionAction,
      IsmChatMessageSelectionAction.delete,
    );
    expect(
      ctx.page.selectedMessage.map((m) => m.messageId),
      containsAll(['img-a', 'img-b']),
    );
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('tapping adds / removes; exit clears', (tester, ctx) async {
    ctx.page.conversation = directConversation();
    final first = message(messageId: 'a', sentAt: 1);
    final second = message(messageId: 'b', sentAt: 2);
    ctx.page.messages = [first, second];
    final context = await pumpContext(tester);
    await drive(
      tester,
      () => ctx.page.onMenuItemSelected(
        IsmChatFocusMenuType.forward,
        first,
        context,
      ),
    );

    ctx.page.onMessageSelect(second);
    expect(ctx.page.selectedMessage.map((m) => m.messageId), ['a', 'b']);

    ctx.page
      ..onMessageSelect(first)
      ..onMessageSelect(second);
    expect(ctx.page.selectedMessage, isEmpty);
    expect(ctx.page.isMessageSeleted, isTrue);
    expect(ctx.page.canForwardSelection, isFalse);

    ctx.page.exitMessageSelection();
    expect(ctx.page.isMessageSeleted, isFalse);
    expect(ctx.page.selectedMessage, isEmpty);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('deleted-for-everyone messages cannot be forwarded',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    final deleted = message(
      messageId: 'gone',
      customType: IsmChatCustomMessageType.deletedForEveryone,
    );
    ctx.page.messages = [deleted];
    ctx.page
      ..isMessageSeleted = true
      ..messageSelectionAction = IsmChatMessageSelectionAction.forward
      ..onMessageSelect(deleted);
    expect(ctx.page.selectedMessage, isNotEmpty);
    expect(ctx.page.canForwardSelection, isFalse);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('confirming delete leaves selection before the API returns',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    final first = message(messageId: 'a', sentAt: 1);
    final second = message(messageId: 'b', sentAt: 2);
    ctx.page.messages = [first, second];

    IsmChatConfirmationRequest? request;
    final saved = IsmChatProperties.chatPageProperties;
    addTearDown(() => IsmChatProperties.chatPageProperties = saved);
    IsmChatProperties.chatPageProperties = IsmChatPageProperties(
      chatConfirmationPresenter: (_, r) async {
        request = r;
        return true;
      },
    );

    final context = await pumpContext(tester);
    await drive(
      tester,
      () => ctx.page.onMenuItemSelected(
        IsmChatFocusMenuType.delete,
        first,
        context,
      ),
    );
    ctx.page.onMessageSelect(second);
    ctx.page.deleteSelectedMessages();
    await tester.pump();
    expect(request?.messageCount, 2);

    request!.actions
        .firstWhere((a) => a.id == IsmChatConfirmationActionId.deleteForMe)
        .onPressed();
    // Synchronously, before the delete request has completed.
    expect(ctx.page.isMessageSeleted, isFalse);
    expect(ctx.page.selectedMessage, isEmpty);

    await drive(tester, () async {});
    expect(ctx.api.requestsTo('/self', method: 'DELETE'), isNotEmpty);
  }, setUpApi: (api) => api.registerSendDefaults());
}
