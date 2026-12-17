// Widget tests for message bubbles and [MessageBubble].
// Skips camera / gallery / video player / Giphy (platform-heavy; see test/README.md).

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/views/chat_page/widget/messages/bubble_time_scope.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// 1×1 transparent PNG so sticker [Image.memory] can decode in widget tests.
final Uint8List _kStickerPngBytes = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0B, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x60, 0x00, 0x02, 0x00,
  0x00, 0x05, 0x00, 0x01, 0x7A, 0x5E, 0xAB, 0x3F, 0x00, 0x00, 0x00, 0x00,
  0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

AttachmentModel _stickerAttachment() => attachment(IsmChatMediaType.sticker)
    .copyWith(bytes: _kStickerPngBytes, mediaUrl: '');

/// Image message whose bytes decode in widget tests (fixture bytes don't).
IsmChatMessageModel _decodableImage({IsmChatMetaData? metaData}) => message(
      customType: IsmChatCustomMessageType.image,
      attachments: [
        attachment(IsmChatMediaType.image)
            .copyWith(bytes: _kStickerPngBytes, mediaUrl: ''),
      ],
      metaData: metaData,
      sentAt: 2001,
    );

void main() {
  chatTestWidgets('MessageBubble renders text body', (tester, ctx) async {
    seedChatPageForUi(
      ctx.page,
      messages: [message(body: 'bubble-via-wrapper')],
    );
    await pumpSdkScreen(
      tester,
      child: MessageBubble(message: ctx.page.messages.first),
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            w.text.toPlainText().contains('bubble-via-wrapper'),
      ),
      findsWidgets,
    );
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('long text bubble shell matches media shell max',
      (tester, ctx) async {
    const screenWidth = 400.0;
    // Enough characters to hit the shared shell max.
    final longBody = List.filled(40, 'word').join(' ');
    final textMsg = message(body: longBody);
    seedChatPageForUi(ctx.page, messages: [textMsg]);
    await pumpSdkScreen(
      tester,
      size: const Size(screenWidth, 800),
      child: MessageBubble(message: textMsg),
    );

    /// Outermost rounded Container: the bubble shell.
    Finder shellOf(Finder root) => find
        .descendant(
          of: root,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).borderRadius != null,
          ),
        )
        .first;

    // Padding.horizontal (5+5) + Border.all(width: 1) on both sides (sent
    // bubbles always resolve a borderColor → primaryColor fallback).
    const horizontalChrome = 10.0 + 2.0;
    final expectedShell = IsmChatMediaGridLayout.chatBubbleShellMaxWidth(
      screenWidth,
      isWeb: false,
      horizontalChrome: horizontalChrome,
    );
    final textShellWidth =
        tester.getSize(shellOf(find.byType(MessageBubble))).width;
    expect(textShellWidth, closeTo(expectedShell, 1));

    // Captioned image must paint the same outer shell width.
    final imageMsg = _decodableImage(
      metaData: IsmChatMetaData(caption: 'With caption'),
    );
    seedChatPageForUi(ctx.page, messages: [imageMsg]);
    await pumpSdkScreen(
      tester,
      size: const Size(screenWidth, 800),
      child: MessageBubble(message: imageMsg),
    );
    final imageShellWidth =
        tester.getSize(shellOf(find.byType(MessageBubble))).width;
    expect(textShellWidth, closeTo(imageShellWidth, 1));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('attachment message types construct MessageBubble widgets',
      (tester, ctx) async {
    final msgs = attachmentMessages();
    seedChatPageForUi(ctx.page, messages: msgs.values.toList());
    for (final m in msgs.values) {
      expect(MessageBubble(message: m), isA<Widget>());
    }
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('reply quote strip matches reply body width',
      (tester, ctx) async {
    final replyMsg = message(
      customType: IsmChatCustomMessageType.reply,
      body: 'Much longer reply text here',
      parentMessageId: 'parent-1',
      metaData: IsmChatMetaData(
        replyMessage: IsmChatReplyMessageModel(
          parentMessageBody: 'hey',
          forMessageType: IsmChatCustomMessageType.text,
        ),
      ),
    );
    seedChatPageForUi(ctx.page, messages: [replyMsg]);
    await pumpSdkScreen(
      tester,
      child: MessageBubble(message: replyMsg),
    );

    final quoteClip = find.descendant(
      of: find.byType(IsmChatReplyMessage),
      matching: find.byType(ClipRRect),
    );
    final textBody = find.descendant(
      of: find.byType(IsmChatReplyMessage),
      matching: find.byType(IsmChatTextMessage),
    );
    expect(quoteClip, findsOneWidget);
    expect(textBody, findsOneWidget);

    final quoteWidth = tester.getSize(quoteClip).width;
    final bodyWidth = tester.getSize(textBody).width;
    expect(quoteWidth, closeTo(bodyWidth, 1));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('short reply bubble stays content-sized',
      (tester, ctx) async {
    const surface = Size(400, 800);

    final replyMsg = message(
      customType: IsmChatCustomMessageType.reply,
      body: 'Hey',
      parentMessageId: 'parent-1',
      metaData: IsmChatMetaData(
        replyMessage: IsmChatReplyMessageModel(
          parentMessageBody: 'Hey',
          forMessageType: IsmChatCustomMessageType.text,
        ),
      ),
    );
    seedChatPageForUi(ctx.page, messages: [replyMsg]);
    await pumpSdkScreen(
      tester,
      size: surface,
      child: MessageBubble(message: replyMsg),
    );

    final replyWidth = tester.getSize(find.byType(IsmChatReplyMessage)).width;
    // Content-sized (quote + body + inline time), not stretched toward the
    // shared media/text maxWidth ([chatMediaBubbleMaxWidth]).
    expect(replyWidth, lessThan(surface.width * 0.4));
  }, setUpApi: (api) => api.registerSendDefaults());

  /// Pumps a reply bubble quoting a parent sent by [parentUserId] and returns
  /// the sender label shown in the quote strip.
  Future<String> pumpReplyQuoteName(
    WidgetTester tester,
    ChatTestContext ctx, {
    required IsmChatConversationModel conversation,
    required bool replySentByMe,
    required String parentUserId,
    bool? parentMessageInitiator,
  }) async {
    final replyMsg = message(
      customType: IsmChatCustomMessageType.reply,
      body: 'reply',
      sentByMe: replySentByMe,
      conversationId: conversation.conversationId!,
      isGroup: conversation.isGroup ?? false,
      parentMessageId: 'parent-unloaded',
      metaData: IsmChatMetaData(
        replyMessage: IsmChatReplyMessageModel(
          parentMessageBody: 'original',
          forMessageType: IsmChatCustomMessageType.text,
          parentMessageUserId: parentUserId,
          parentMessageInitiator: parentMessageInitiator,
        ),
      ),
    );
    seedChatPageForUi(
      ctx.page,
      conversation: conversation,
      messages: [replyMsg],
    );
    await pumpSdkScreen(tester, child: MessageBubble(message: replyMsg));
    final quoteTexts = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(IsmChatReplyMessage),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .whereType<String>()
        .toList();
    return quoteTexts.first;
  }

  chatTestWidgets('group: own reply to own message quotes "You"',
      (tester, ctx) async {
    // Initiator flag missing (other client / server round-trip) parses false.
    final name = await pumpReplyQuoteName(
      tester,
      ctx,
      conversation: groupConversation(),
      replySentByMe: true,
      parentUserId: kMeId,
    );
    expect(name, IsmChatStrings.you);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('group: other member quoting a third member shows their name',
      (tester, ctx) async {
    final name = await pumpReplyQuoteName(
      tester,
      ctx,
      conversation: groupConversation(),
      replySentByMe: false,
      parentUserId: 'user-third',
      parentMessageInitiator: false,
    );
    expect(name, 'Third');
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('1:1: opponent quoting my message shows "You"',
      (tester, ctx) async {
    final name = await pumpReplyQuoteName(
      tester,
      ctx,
      conversation: directConversation(),
      replySentByMe: false,
      parentUserId: kMeId,
      parentMessageInitiator: false,
    );
    expect(name, IsmChatStrings.you);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('1:1: opponent quoting own message shows opponent name',
      (tester, ctx) async {
    final name = await pumpReplyQuoteName(
      tester,
      ctx,
      conversation: directConversation(),
      replySentByMe: false,
      parentUserId: kOpponentId,
      parentMessageInitiator: true,
    );
    expect(name, kOpponentName);
  }, setUpApi: (api) => api.registerSendDefaults());

  /// Outermost rounded Container: the bubble (inner ones: avatar, time pill).
  Finder messageBubbleShell() => find
      .descendant(
        of: find.byType(MessageBubble),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).borderRadius != null,
        ),
      )
      .first;

  chatTestWidgets('short reply ignores theme minWidth unlike plain text',
      (tester, ctx) async {
    const surface = Size(400, 800);
    // Use a large min so short quote chrome stays below the theme floor.
    final themeMinWidth = surface.width * 0.5;

    IsmChatConfig.chatLightTheme = IsmChatThemeData(
      chatPageTheme: IsmChatPageTheme(
        messageConstraints: IsmChatMessageConstraints(
          messageConstraints: BoxConstraints(
            maxWidth: surface.width * 0.8,
            minWidth: themeMinWidth,
          ),
        ),
      ),
    );

    final replyMsg = message(
      customType: IsmChatCustomMessageType.reply,
      body: 'I',
      parentMessageId: 'parent-1',
      metaData: IsmChatMetaData(
        replyMessage: IsmChatReplyMessageModel(
          parentMessageBody: 'J',
          forMessageType: IsmChatCustomMessageType.text,
        ),
      ),
    );
    final textMsg = message(body: 'I');

    seedChatPageForUi(ctx.page, messages: [replyMsg]);
    await pumpSdkScreen(
      tester,
      size: surface,
      child: MessageBubble(message: replyMsg),
    );

    final replyContentWidth =
        tester.getSize(find.byType(IsmChatReplyMessage)).width;
    final replyShellWidth = tester.getSize(messageBubbleShell()).width;
    // Shell adds bubble padding (~12px) around the reply column.
    expect(replyShellWidth, lessThan(themeMinWidth - 1));
    expect(replyShellWidth - replyContentWidth, lessThan(20));

    seedChatPageForUi(ctx.page, messages: [textMsg]);
    await pumpSdkScreen(
      tester,
      size: surface,
      child: MessageBubble(message: textMsg),
    );

    final textShellWidth = tester.getSize(messageBubbleShell()).width;
    expect(textShellWidth, greaterThanOrEqualTo(themeMinWidth - 1));
  }, setUpApi: (api) => api.registerSendDefaults());

  for (final themeMaxWidth in <double?>[null, 220]) {
    // Location is left out: its thumbnail is a GoogleMap platform view.
    for (final type in [
      IsmChatCustomMessageType.text,
      IsmChatCustomMessageType.file,
      IsmChatCustomMessageType.audio,
      IsmChatCustomMessageType.image,
      IsmChatCustomMessageType.video,
      IsmChatCustomMessageType.contact,
      IsmChatCustomMessageType.multipleAttachments,
    ]) {
      chatTestWidgets(
          'long ${type.name} quote does not overflow '
          '(theme maxWidth: $themeMaxWidth)', (tester, ctx) async {
        final previousTheme = IsmChatConfig.chatTheme;
        addTearDown(() => IsmChatConfig.chatLightTheme = previousTheme);
        if (themeMaxWidth != null) {
          IsmChatConfig.chatLightTheme = IsmChatThemeData(
            chatPageTheme: IsmChatPageTheme(
              messageConstraints: IsmChatMessageConstraints(
                messageConstraints: BoxConstraints(maxWidth: themeMaxWidth),
              ),
            ),
          );
        }
        final replyMsg = message(
          customType: IsmChatCustomMessageType.reply,
          body: 'Ok',
          parentMessageId: 'parent-1',
          metaData: IsmChatMetaData(
            replyMessage: IsmChatReplyMessageModel(
              parentMessageBody:
                  '${List.filled(8, 'Quarterly_Report').join('_')}.pdf',
              parentMessageMessageType: type,
              parentMessageAttachmentDuration: 75,
              forMessageType: IsmChatCustomMessageType.text,
            ),
          ),
        );
        seedChatPageForUi(ctx.page, messages: [replyMsg]);
        await pumpSdkScreen(
          tester,
          size: const Size(360, 800),
          child: MessageBubble(message: replyMsg),
        );

        // Layout overflow is reported as an exception.
        expect(tester.takeException(), isNull);
        final quoteText = find.byWidgetPredicate(
          (w) =>
              w is RichText &&
              w.text.toPlainText().startsWith('Quarterly_Report'),
        );
        expect(quoteText, findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(quoteText).didExceedMaxLines,
          isTrue,
        );
      }, setUpApi: (api) => api.registerSendDefaults());
    }
  }

  chatTestWidgets('long quote with short reply keeps quote strip full width',
      (tester, ctx) async {
    final replyMsg = message(
      customType: IsmChatCustomMessageType.reply,
      body: 'Ok',
      parentMessageId: 'parent-1',
      metaData: IsmChatMetaData(
        replyMessage: IsmChatReplyMessageModel(
          parentMessageBody: 'Long message bzbbz long message bzbbz',
          forMessageType: IsmChatCustomMessageType.text,
        ),
      ),
    );
    seedChatPageForUi(ctx.page, messages: [replyMsg]);
    await pumpSdkScreen(
      tester,
      child: MessageBubble(message: replyMsg),
    );

    final replyBubble = find.byType(IsmChatReplyMessage);
    final quoteClip = find.descendant(
      of: replyBubble,
      matching: find.byType(ClipRRect),
    );
    final bubbleWidth = tester.getSize(replyBubble).width;
    final quoteWidth = tester.getSize(quoteClip).width;
    expect(quoteWidth, closeTo(bubbleWidth, 1));
    expect(bubbleWidth, greaterThan(120));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('short parent quote still spans the reply bubble width',
      (tester, ctx) async {
    final replyMsg = message(
      customType: IsmChatCustomMessageType.reply,
      body: 'Hey',
      parentMessageId: 'parent-1',
      metaData: IsmChatMetaData(
        replyMessage: IsmChatReplyMessageModel(
          parentMessageBody: 'Hey',
          forMessageType: IsmChatCustomMessageType.text,
        ),
      ),
    );
    seedChatPageForUi(ctx.page, messages: [replyMsg]);
    await pumpSdkScreen(
      tester,
      child: MessageBubble(message: replyMsg),
    );

    final replyBubble = find.byType(IsmChatReplyMessage);
    final quoteClip = find.descendant(
      of: replyBubble,
      matching: find.byType(ClipRRect),
    );
    expect(quoteClip, findsOneWidget);

    final bubbleWidth = tester.getSize(replyBubble).width;
    final quoteWidth = tester.getSize(quoteClip).width;
    expect(quoteWidth, closeTo(bubbleWidth, 1));
  }, setUpApi: (api) => api.registerSendDefaults());

  /// WhatsApp-style: a one-line text keeps the time on its own line's end, so
  /// the bubble is about one text line tall (no 20px time strip, no minHeight).
  chatTestWidgets('one-line text keeps time inline and stays compact',
      (tester, ctx) async {
    final textMsg = message(body: 'Hey');
    seedChatPageForUi(ctx.page, messages: [textMsg]);
    await pumpSdkScreen(
      tester,
      size: const Size(400, 800),
      child: MessageBubble(message: textMsg),
    );

    final bodyText = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains('Hey'),
    );
    expect(bodyText, findsOneWidget);
    final span = tester.widget<RichText>(bodyText).text as TextSpan;
    expect(span.children!.last, isA<WidgetSpan>());

    final shell = messageBubbleShell();
    // One text line plus the extra 5px top / bottom for plain text.
    expect(tester.getSize(shell).height, inInclusiveRange(44, 50));

    // Time overlay sits on the text's last line, not below it.
    final timeRow = find.descendant(
      of: find.byType(MessageBubble),
      matching: find.byType(IsmChatMessageTimeStatusRow),
    );
    expect(timeRow, findsOneWidget);
    expect(
      tester.getTopLeft(timeRow).dy,
      lessThan(tester.getBottomLeft(bodyText).dy),
    );
    // ...and to the right of the last glyph (no overlap with the text).
    final paragraph = tester.renderObject<RenderParagraph>(bodyText);
    final glyphs = paragraph.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 3),
    );
    final textEnd = paragraph.localToGlobal(Offset(glyphs.last.right, 0)).dx;
    expect(tester.getTopLeft(timeRow).dx, greaterThan(textEnd));
  }, setUpApi: (api) => api.registerSendDefaults());

  /// Whatever the last line's length, the inline time never covers a glyph:
  /// it sits beside the last line or wraps onto its own line.
  chatTestWidgets('inline time never overlaps text at any length',
      (tester, ctx) async {
    for (var words = 1; words <= 24; words++) {
      final body = List.filled(words, 'abcd').join(' ');
      final textMsg = message(body: body, messageId: 'm-$words');
      seedChatPageForUi(ctx.page, messages: [textMsg]);
      await pumpSdkScreen(
        tester,
        size: const Size(400, 800),
        child: MessageBubble(message: textMsg),
      );

      final bodyText = find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().startsWith(body),
      );
      final paragraph = tester.renderObject<RenderParagraph>(bodyText);
      final timeRect = tester.getRect(
        find.descendant(
          of: find.byType(MessageBubble),
          matching: find.byType(IsmChatMessageTimeStatusRow),
        ),
      );
      final shellRect = tester.getRect(messageBubbleShell());
      expect(
          shellRect.contains(timeRect.bottomRight - const Offset(1, 1)), isTrue,
          reason: '$words words: time inside bubble');
      for (final box in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: body.length),
      )) {
        final glyphRect = Rect.fromPoints(
          paragraph.localToGlobal(Offset(box.left, box.top)),
          paragraph.localToGlobal(Offset(box.right, box.bottom)),
        );
        expect(glyphRect.overlaps(timeRect), isFalse,
            reason: '$words words: time overlaps text');
      }
    }
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('link-preview text keeps the bottom time strip',
      (tester, ctx) async {
    final linkMsg = message(body: 'see https://example.com');
    expect(linkMsg.hasValidWebLink, isTrue);
    expect(linkMsg.isWideMediaBubble, isTrue);
    seedChatPageForUi(ctx.page, messages: [linkMsg]);
    await pumpSdkScreen(
      tester,
      size: const Size(400, 800),
      child: MessageBubble(message: linkMsg),
    );
    final bodyText = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains('example.com'),
    );
    final span = tester.widget<RichText>(bodyText.first).text as TextSpan;
    expect(span.children!.whereType<WidgetSpan>(), isEmpty);

    // Link preview fills the shared media width (same as document / image).
    final preview = find.byType(LinkPreviewView);
    expect(preview, findsOneWidget);
    const screenWidth = 400.0;
    final expectedMediaWidth = IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
      screenWidth,
      isWeb: false,
    );
    expect(
      tester.getSize(preview).width,
      closeTo(expectedMediaWidth, 1),
    );
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('contact bubble: flat layout with chevron and own time row',
      (tester, ctx) async {
    final contactMsg = attachmentMessages()[IsmChatCustomMessageType.contact]!;
    seedChatPageForUi(ctx.page, messages: [contactMsg]);
    await pumpSdkScreen(
      tester,
      size: const Size(400, 800),
      child: MessageBubble(message: contactMsg),
    );

    final contact = find.byType(IsmChatContactMessage);
    expect(
      find.descendant(
        of: contact,
        matching: find.byIcon(Icons.chevron_right_rounded),
      ),
      findsOneWidget,
    );

    // Exactly one time row, painted by the contact above its divider.
    final timeRow = find.descendant(
      of: find.byType(MessageBubble),
      matching: find.byType(IsmChatMessageTimeStatusRow),
    );
    expect(timeRow, findsOneWidget);
    expect(
      find.descendant(of: contact, matching: timeRow),
      findsOneWidget,
    );
    final divider =
        find.descendant(of: contact, matching: find.byType(Divider));
    expect(
      tester.getBottomLeft(timeRow).dy,
      lessThanOrEqualTo(tester.getTopLeft(divider).dy),
    );
    expect(
      tester.getTopLeft(find.textContaining('View')).dy,
      greaterThan(tester.getTopLeft(divider).dy),
    );

    // No inner tinted card: fills the bubble at media width (same as
    // document / single image via chatMediaBubbleMaxWidth).
    final shellWidth = tester.getSize(messageBubbleShell()).width;
    final contactWidth = tester.getSize(contact).width;
    expect(contactWidth, greaterThan(shellWidth - 16));
    const screenWidth = 400.0;
    final expectedMediaWidth = IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
      screenWidth,
      isWeb: false,
    );
    expect(contactWidth, closeTo(expectedMediaWidth, 1));
  }, setUpApi: (api) => api.registerSendDefaults());

  group('time placement per bubble type', () {
    setUp(configureChatSdk);
    tearDown(resetChatSdk);

    const inline = IsmChatTimePlacement.inline;
    const strip = IsmChatTimePlacement.strip;
    const onMedia = IsmChatTimePlacement.onMedia;
    const own = IsmChatTimePlacement.own;
    const multiBody = 'AttachmentMessage:Multiple';

    IsmChatTimePlacement place(IsmChatMessageModel m) =>
        ismChatBubbleTimePlacement(m);
    IsmChatMetaData caption(String text) => IsmChatMetaData(caption: text);
    IsmChatMessageModel reply(
      IsmChatCustomMessageType bodyType, {
      String body = 'Hey',
      String? captionText,
      List<AttachmentModel>? attachments,
    }) =>
        message(
          customType: IsmChatCustomMessageType.reply,
          body: body,
          attachments: attachments,
          metaData: IsmChatMetaData(
            caption: captionText,
            replyMessage: IsmChatReplyMessageModel(
              parentMessageBody: 'parent',
              forMessageType: bodyType,
            ),
          ),
        );
    IsmChatMessageModel multi(List<IsmChatMediaType> types,
            {String? captionText}) =>
        message(
          customType: IsmChatCustomMessageType.multipleAttachments,
          body: multiBody,
          attachments: [for (final t in types) attachment(t)],
          metaData: captionText == null ? null : caption(captionText),
        );

    test('text', () {
      expect(place(message(body: 'Hey')), inline);
      expect(
        place(message(
          customType: IsmChatCustomMessageType.bulkAction,
          body: 'Hey',
        )),
        inline,
      );
      expect(
        place(message(
          body: '😀',
          metaData: IsmChatMetaData(isOnelyEmoji: true),
        )),
        strip,
      );
      expect(place(message(body: 'see https://example.com')), strip);
    });

    test('reply', () {
      expect(place(reply(IsmChatCustomMessageType.text)), inline);
      expect(
        place(reply(IsmChatCustomMessageType.text,
            body: 'see https://example.com')),
        strip,
      );
      final image = [attachment(IsmChatMediaType.image)];
      expect(
        place(reply(IsmChatCustomMessageType.image,
            attachments: image, captionText: 'nice')),
        inline,
      );
      expect(
        place(reply(IsmChatCustomMessageType.image, attachments: image)),
        onMedia,
      );
      expect(place(reply(IsmChatCustomMessageType.audio)), strip);
      expect(place(reply(IsmChatCustomMessageType.contact)), strip);
    });

    test('image, gif, video', () {
      final msgs = attachmentMessages();
      final image = msgs[IsmChatCustomMessageType.image]!;
      final video = msgs[IsmChatCustomMessageType.video]!;
      expect(place(image), onMedia);
      expect(place(image.copyWith(metaData: caption('nice'))), inline);
      expect(place(image.copyWith(metaData: caption('   '))), onMedia);
      final gif = message(
        customType: IsmChatCustomMessageType.image,
        attachments: [attachment(IsmChatMediaType.gif)],
        metaData: caption('ignored for GIFs'),
      );
      expect(place(gif), onMedia);
      expect(place(video), onMedia);
      expect(place(video.copyWith(metaData: caption('clip'))), inline);
    });

    test('grids and multiple attachments', () {
      final tiles = [
        message(
          customType: IsmChatCustomMessageType.image,
          attachments: [attachment(IsmChatMediaType.image)],
          sentAt: 1,
        ),
        message(
          customType: IsmChatCustomMessageType.image,
          attachments: [attachment(IsmChatMediaType.image)],
          sentAt: 2,
        ),
      ];
      expect(
        ismChatBubbleTimePlacement(tiles.first, groupedMedia: tiles),
        onMedia,
      );
      expect(
        ismChatBubbleTimePlacement(
          tiles.first,
          groupedMedia: [
            tiles.first,
            tiles.last.copyWith(metaData: caption('trip')),
          ],
        ),
        inline,
      );

      const img = IsmChatMediaType.image;
      const vid = IsmChatMediaType.video;
      const doc = IsmChatMediaType.file;
      const aud = IsmChatMediaType.audio;
      expect(place(multi([img, vid])), onMedia);
      expect(place(multi([img, vid], captionText: 'trip')), inline);
      expect(place(multi([img])), onMedia);
      expect(place(multi([vid], captionText: 'clip')), inline);
      expect(place(multi([doc, doc])), strip);
      expect(place(multi([doc, doc], captionText: 'docs')), inline);
      expect(place(multi([aud, doc], captionText: 'mix')), inline);
      expect(place(multi([img, doc], captionText: 'mix')), strip);
      expect(place(multi([aud])), strip);
    });

    test('other bubbles', () {
      final msgs = attachmentMessages();
      expect(place(msgs[IsmChatCustomMessageType.contact]!), own);
      for (final type in [
        IsmChatCustomMessageType.audio,
        IsmChatCustomMessageType.file,
        IsmChatCustomMessageType.location,
      ]) {
        expect(place(msgs[type]!), strip, reason: type.name);
      }
      for (final type in [
        IsmChatCustomMessageType.deletedForMe,
        IsmChatCustomMessageType.deletedForEveryone,
        IsmChatCustomMessageType.forward,
        IsmChatCustomMessageType.productLink,
        IsmChatCustomMessageType.audioCall,
      ]) {
        expect(place(message(customType: type)), inline, reason: type.name);
      }
      for (final type in [
        IsmChatCustomMessageType.link,
        IsmChatCustomMessageType.oneToOneCall,
        IsmChatCustomMessageType.aboutText,
      ]) {
        expect(place(message(customType: type)), strip, reason: type.name);
      }
      final restricted = message(
        customType: IsmChatCustomMessageType.image,
        body: '',
        attachments: [
          attachment(IsmChatMediaType.image).copyWith(restricted: true),
        ],
      );
      expect(place(restricted), strip);
      expect(place(restricted.copyWith(metaData: caption('cap'))), inline);
    });
  });

  Finder timeRowIn(Finder of) => find.descendant(
        of: of,
        matching: find.byType(IsmChatMessageTimeStatusRow),
      );

  /// Fails if the bubble's time row overlaps any glyph of [paragraph].
  void expectTimeClearOf(WidgetTester tester, Finder paragraphFinder,
      {String reason = ''}) {
    final paragraph = tester.renderObject<RenderParagraph>(paragraphFinder);
    final timeRect = tester.getRect(timeRowIn(find.byType(MessageBubble)));
    final text = paragraph.text.toPlainText();
    // The trailing placeholder is the spacer the time is meant to cover.
    final end = text.endsWith('￼') ? text.length - 1 : text.length;
    for (final box in paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: end),
    )) {
      final glyph = Rect.fromPoints(
        paragraph.localToGlobal(Offset(box.left, box.top)),
        paragraph.localToGlobal(Offset(box.right, box.bottom)),
      );
      expect(glyph.overlaps(timeRect), isFalse, reason: reason);
    }
  }

  chatTestWidgets('text reply keeps time inline and drops the 40px strip',
      (tester, ctx) async {
    for (final body in ['Hey', List.filled(18, 'abcd').join(' ')]) {
      final replyMsg = message(
        customType: IsmChatCustomMessageType.reply,
        body: body,
        parentMessageId: 'parent-1',
        metaData: IsmChatMetaData(
          replyMessage: IsmChatReplyMessageModel(
            parentMessageBody: 'Hey',
            forMessageType: IsmChatCustomMessageType.text,
          ),
        ),
      );
      seedChatPageForUi(ctx.page, messages: [replyMsg]);
      await pumpSdkScreen(
        tester,
        size: const Size(400, 800),
        child: MessageBubble(message: replyMsg),
      );

      final bodyText = find.descendant(
        of: find.byType(IsmChatTextMessage),
        matching: find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().startsWith(body),
        ),
      );
      final span = tester.widget<RichText>(bodyText).text as TextSpan;
      expect(span.children!.last, isA<WidgetSpan>());
      expectTimeClearOf(tester, bodyText, reason: body);

      // Under the reply text: only the bubble's 5px pad + 2px text pad.
      final shellBottom = tester.getBottomLeft(messageBubbleShell()).dy;
      final textBottom = tester.getBottomLeft(bodyText).dy;
      expect(shellBottom - textBottom, lessThan(12), reason: body);
    }
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('captioned image keeps time on the caption line',
      (tester, ctx) async {
    final imageMsg =
        _decodableImage(metaData: IsmChatMetaData(caption: 'Sunset'));
    seedChatPageForUi(ctx.page, messages: [imageMsg]);
    await pumpSdkScreen(
      tester,
      size: const Size(400, 800),
      child: MessageBubble(message: imageMsg),
    );

    final captionText = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().startsWith('Sunset'),
    );
    final span = tester.widget<RichText>(captionText).text as TextSpan;
    expect(span.children!.last, isA<WidgetSpan>());
    expect(find.byType(IsmChatMediaTimeChip), findsNothing);
    expect(timeRowIn(find.byType(MessageBubble)), findsOneWidget);
    expectTimeClearOf(tester, captionText);
    final shellBottom = tester.getBottomLeft(messageBubbleShell()).dy;
    expect(shellBottom - tester.getBottomLeft(captionText).dy, lessThan(8));
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('uncaptioned image shows the time pill on the image',
      (tester, ctx) async {
    final imageMsg = _decodableImage();
    seedChatPageForUi(ctx.page, messages: [imageMsg]);
    await pumpSdkScreen(
      tester,
      size: const Size(400, 800),
      child: MessageBubble(message: imageMsg),
    );

    final chip = find.byType(IsmChatMediaTimeChip);
    expect(chip, findsOneWidget);
    // The only time row is the one inside the pill (no bubble overlay).
    expect(timeRowIn(find.byType(MessageBubble)), findsOneWidget);
    expect(timeRowIn(chip), findsOneWidget);
    final imageRect = tester.getRect(find.byType(IsmChatImageMessage));
    final chipRect = tester.getRect(chip);
    expect(imageRect.contains(chipRect.topLeft), isTrue);
    expect(
        imageRect.contains(chipRect.bottomRight - const Offset(1, 1)), isTrue);
    // No strip: the bubble hugs the image (5px pad).
    expect(
      tester.getBottomLeft(messageBubbleShell()).dy - imageRect.bottom,
      lessThan(8),
    );
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('media grid: pill without caption, inline time with one',
      (tester, ctx) async {
    AttachmentModel tile() => attachment(IsmChatMediaType.image)
        .copyWith(bytes: _kStickerPngBytes, mediaUrl: '');
    IsmChatMessageModel grid({String? caption}) => message(
          customType: IsmChatCustomMessageType.multipleAttachments,
          body: 'AttachmentMessage:Multiple',
          attachments: [tile(), tile()],
          metaData: caption == null ? null : IsmChatMetaData(caption: caption),
        );

    final plain = grid();
    seedChatPageForUi(ctx.page, messages: [plain]);
    await pumpSdkScreen(
      tester,
      size: const Size(400, 800),
      child: MessageBubble(message: plain),
    );
    final gridFinder = find.byType(IsmChatMediaGridMessage);
    expect(gridFinder, findsOneWidget);
    expect(
      find.descendant(
          of: gridFinder, matching: find.byType(IsmChatMediaTimeChip)),
      findsOneWidget,
    );

    final captioned = grid(caption: 'Trip');
    seedChatPageForUi(ctx.page, messages: [captioned]);
    await pumpSdkScreen(
      tester,
      size: const Size(400, 800),
      child: MessageBubble(message: captioned),
    );
    expect(find.byType(IsmChatMediaTimeChip), findsNothing);
    final captionText = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().startsWith('Trip'),
    );
    final span = tester.widget<RichText>(captionText).text as TextSpan;
    expect(span.children!.last, isA<WidgetSpan>());
    expectTimeClearOf(tester, captionText);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('video thumbnail fills its frame and carries the pill',
      (tester, ctx) async {
    final videoMsg = attachmentMessages()[IsmChatCustomMessageType.video]!;
    seedChatPageForUi(ctx.page, messages: [videoMsg]);
    await pumpSdkScreen(
      tester,
      size: const Size(400, 800),
      child: MessageBubble(message: videoMsg),
    );

    final thumb = find.descendant(
      of: find.byType(IsmChatVideoMessage),
      matching: find.byType(IsmChatImage),
    );
    final frame = find.ancestor(of: thumb, matching: find.byType(Stack)).first;
    expect(tester.getSize(thumb), tester.getSize(frame));
    expect(
      find.descendant(
        of: find.byType(IsmChatVideoMessage),
        matching: find.byType(IsmChatMediaTimeChip),
      ),
      findsOneWidget,
    );
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('deleted message keeps the time on its row',
      (tester, ctx) async {
    final deleted = message(
      customType: IsmChatCustomMessageType.deletedForEveryone,
      body: '',
    );
    seedChatPageForUi(ctx.page, messages: [deleted]);
    await pumpSdkScreen(
      tester,
      size: const Size(400, 800),
      child: MessageBubble(message: deleted),
    );

    final row = find.descendant(
      of: find.byType(IsmChatDeletedMessage),
      matching: find.byType(Row),
    );
    final rowRect = tester.getRect(row.first);
    final timeRect = tester.getRect(timeRowIn(find.byType(MessageBubble)));
    expect(timeRect.top, greaterThanOrEqualTo(rowRect.top));
    expect(timeRect.left,
        greaterThan(tester.getRect(find.byType(Text).first).right));
  }, setUpApi: (api) => api.registerSendDefaults());

  testWidgets('outside MessageBubble: no spacer and no time pill',
      (tester) async {
    configureChatSdk();
    addTearDown(resetChatSdk);
    await pumpChatHost(
      tester,
      child: Column(
        children: [
          IsmChatTextMessage(message(body: 'standalone')),
          IsmChatImageMessage(_decodableImage()),
        ],
      ),
    );
    final text = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().startsWith('standalone'),
    );
    final span = tester.widget<RichText>(text).text as TextSpan;
    expect(span.children!.whereType<WidgetSpan>(), isEmpty);
    expect(find.byType(IsmChatMediaTimeChip), findsNothing);
  });

  testWidgets('IsmChatDateMessage shows the date label', (tester) async {
    configureChatSdk();
    addTearDown(resetChatSdk);
    await pumpChatHost(
      tester,
      child: IsmChatDateMessage(message(body: 'March 1, 2026')),
    );
    expect(find.text('March 1, 2026'), findsOneWidget);
  });

  /// Sent/received sticker time uses [IsmChatStickerTimeCapsule] with bubble
  /// theme colors (not the bottom-right overlay used by text/media bubbles).
  chatTestWidgets('sticker time capsule uses sender and receiver bubble colors',
      (tester, ctx) async {
    const senderBubble = Color(0xFFD9FDD3);
    const receiverBubble = Color(0xFFFFFFFF);

    const senderBorder = Color(0xFFB7E0B0);
    const receiverBorder = Color(0xFFE0E0E0);

    IsmChatConfig.chatBrightness = Brightness.light;
    IsmChatConfig.chatLightTheme = IsmChatThemeData(
      chatPageTheme: IsmChatPageTheme(
        selfMessageTheme: IsmChatMessageTheme(
          backgroundColor: senderBubble,
          borderColor: senderBorder,
          timeStyle: const TextStyle(color: Color(0xFF667781), fontSize: 11),
        ),
        opponentMessageTheme: IsmChatMessageTheme(
          backgroundColor: receiverBubble,
          borderColor: receiverBorder,
          timeStyle: const TextStyle(color: Color(0xFF667781), fontSize: 11),
        ),
      ),
    );
    addTearDown(() {
      IsmChatConfig.chatLightTheme = IsmChatThemeData.light();
      IsmChatConfig.chatBrightness = null;
    });

    final sentSticker = message(
      customType: IsmChatCustomMessageType.image,
      body: IsmChatStrings.sticker,
      attachments: [_stickerAttachment()],
      sentByMe: true,
      sentAt: 1700000000000,
      messageId: 'sticker-sent',
    );
    final receivedSticker = message(
      customType: IsmChatCustomMessageType.image,
      body: IsmChatStrings.sticker,
      attachments: [_stickerAttachment()],
      sentByMe: false,
      sentAt: 1700000060000,
      messageId: 'sticker-received',
    );

    seedChatPageForUi(ctx.page, messages: [sentSticker]);
    await pumpSdkScreen(
      tester,
      child: MessageBubble(message: sentSticker),
    );
    await tester.pump();

    expect(find.byType(IsmChatStickerTimeCapsule), findsOneWidget);
    // Time lives inside the capsule (under-sticker path), not a free overlay.
    expect(
      find.descendant(
        of: find.byType(IsmChatStickerTimeCapsule),
        matching: find.byType(IsmChatMessageTimeStatusRow),
      ),
      findsOneWidget,
    );

    final sentCapsule = tester.widget<Container>(
      find.descendant(
        of: find.byType(IsmChatStickerTimeCapsule),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).borderRadius != null,
        ),
      ),
    );
    final sentDecoration = sentCapsule.decoration! as BoxDecoration;
    expect(sentDecoration.color, senderBubble);
    expect(sentDecoration.border?.top.color, senderBorder);
    expect(sentDecoration.borderRadius, isNotNull);
    // Sent: sticker + capsule share a shrink-wrapped end-aligned column.
    final sentColumn = tester.widget<Column>(
      find
          .descendant(
            of: find.byType(MessageBubble),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Column &&
                  w.crossAxisAlignment == CrossAxisAlignment.end &&
                  w.mainAxisSize == MainAxisSize.min,
            ),
          )
          .first,
    );
    expect(sentColumn.crossAxisAlignment, CrossAxisAlignment.end);
    final sentStickerRight =
        tester.getTopRight(find.byType(IsmChatImageMessage));
    final sentCapsuleRight =
        tester.getTopRight(find.byType(IsmChatStickerTimeCapsule));
    expect(sentCapsuleRight.dx, closeTo(sentStickerRight.dx, 1));
    expect(
      tester.getTopLeft(find.byType(IsmChatStickerTimeCapsule)).dy,
      greaterThan(tester.getBottomLeft(find.byType(IsmChatImageMessage)).dy),
    );

    seedChatPageForUi(ctx.page, messages: [receivedSticker]);
    await pumpSdkScreen(
      tester,
      child: MessageBubble(message: receivedSticker),
    );
    await tester.pump();

    expect(find.byType(IsmChatStickerTimeCapsule), findsOneWidget);
    final receivedCapsule = tester.widget<Container>(
      find.descendant(
        of: find.byType(IsmChatStickerTimeCapsule),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).borderRadius != null,
        ),
      ),
    );
    final receivedDecoration = receivedCapsule.decoration! as BoxDecoration;
    expect(receivedDecoration.color, receiverBubble);
    expect(receivedDecoration.border?.top.color, receiverBorder);
    final receivedColumn = tester.widget<Column>(
      find
          .descendant(
            of: find.byType(MessageBubble),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Column &&
                  w.crossAxisAlignment == CrossAxisAlignment.start &&
                  w.mainAxisSize == MainAxisSize.min,
            ),
          )
          .first,
    );
    expect(receivedColumn.crossAxisAlignment, CrossAxisAlignment.start);
    final receivedStickerLeft =
        tester.getTopLeft(find.byType(IsmChatImageMessage));
    final receivedCapsuleLeft =
        tester.getTopLeft(find.byType(IsmChatStickerTimeCapsule));
    expect(receivedCapsuleLeft.dx, closeTo(receivedStickerLeft.dx, 1));
  }, setUpApi: (api) => api.registerSendDefaults());
}
