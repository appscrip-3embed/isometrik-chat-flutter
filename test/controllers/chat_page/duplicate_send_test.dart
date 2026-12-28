import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_bootstrap.dart';

/// A pending flush (reconnect, chat open) during a live send must not post the
/// message a second time. Production showed one tap stored as two messages.
const _slow = Duration(seconds: 2);

List<RecordedRequest> _posts(ChatTestContext ctx) =>
    ctx.api.requestsForPath('/chat/message', method: 'POST');

Future<void> _seed(WidgetTester tester, ChatTestContext ctx) async {
  await tester.runAsync(
    () => ctx.db!.saveConversation(conversation: directConversation()),
  );
  ctx.page
    ..conversation = directConversation()
    ..currentUser = me();
  ctx.conversations.userDetails = me();
}

Future<Map<String, IsmChatMessageModel>> _pending(
  WidgetTester tester,
  ChatTestContext ctx,
) async =>
    await drive<Map<String, IsmChatMessageModel>?>(
      tester,
      () => ctx.db!.getMessage(kDirectConversationId, IsmChatDbBox.pending),
    ) ??
    {};

Future<void> _flush(WidgetTester tester, ChatTestContext ctx) =>
    drive(tester, ctx.conversations.sendPendingMessgae);

/// The flush ran mid-send; let everything finish and flush once more.
Future<void> _expectSentOnce(WidgetTester tester, ChatTestContext ctx) async {
  await settle(tester, rounds: 25);
  await _flush(tester, ctx);
  expect(_posts(ctx), hasLength(1));
  expect(await _pending(tester, ctx), isEmpty);
}

void _slowPost(FakeChatApi api) => api
  ..registerSendDefaults()
  ..on('POST', '/chat/message',
      FakeResponse.json({'messageId': 'server-msg'}, delay: _slow))
  ..on('POST', '/presignedurls', _presigned);

void _slowUpload(FakeChatApi api) => api
  ..registerSendDefaults()
  ..on('PUT', '/upload', const FakeResponse('{}', delay: _slow));

final _presigned = FakeResponse.json({
  'presignedUrls': [
    {
      'mediaUrl': 'https://cdn.test/media.bin',
      'mediaPresignedUrl': 'https://chat.test/upload',
      'mediaId': 'media-1',
      'ttl': 60,
    }
  ]
});

WebMediaModel _image() => WebMediaModel(
      platformFile: IsmchPlatformFile(
        name: 'photo.jpg',
        extension: 'jpg',
        bytes: Uint8List.fromList(const [1, 2, 3, 4]),
        size: 4,
        path: '',
      ),
      isVideo: false,
      dataSize: '4 B',
    );

void _sendText(ChatTestContext ctx) {
  ctx.page.chatInputController.text = 'This looks useful';
  ctx.page.sendTextMessage(
    conversationId: kDirectConversationId,
    userId: kOpponentId,
  );
}

void main() {
  chatTestWidgets('text: a flush during the send does not post it again',
      (tester, ctx) async {
    await _seed(tester, ctx);
    _sendText(ctx);
    await pumpUntil(tester, () => _posts(ctx).isNotEmpty);
    expect(await _pending(tester, ctx), hasLength(1));
    await _flush(tester, ctx);
    await _expectSentOnce(tester, ctx);
  }, setUpApi: _slowPost);

  chatTestWidgets('text: a failed send is retried by the flush it blocked',
      (tester, ctx) async {
    await _seed(tester, ctx);
    ctx.api.onDynamic(
      'POST',
      '/chat/message',
      (_) => _posts(ctx).length == 1
          ? const FakeResponse(
              '',
              delay: _slow,
              error: SocketException('dropped'),
            )
          : FakeResponse.json({'messageId': 'server-msg'}),
    );
    _sendText(ctx);
    await pumpUntil(tester, () => _posts(ctx).isNotEmpty);
    await _flush(tester, ctx);
    expect(_posts(ctx), hasLength(1));
    // No new reconnect: the skipped flush runs when the send has failed.
    await pumpUntil(tester, () => _posts(ctx).length > 1);
    await settle(tester);
    expect(_posts(ctx), hasLength(2));
    expect(await _pending(tester, ctx), isEmpty);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('text: a send the server rejected is not retried',
      (tester, ctx) async {
    await _seed(tester, ctx);
    _sendText(ctx);
    await pumpUntil(tester, () => _posts(ctx).isNotEmpty);
    await _flush(tester, ctx);
    await _expectSentOnce(tester, ctx);
  }, setUpApi: (api) {
    api
      ..registerSendDefaults()
      ..on('POST', '/chat/message',
          const FakeResponse('{}', status: 500, delay: _slow));
  });

  chatTestWidgets('text: a failed send without a flush stays pending',
      (tester, ctx) async {
    await _seed(tester, ctx);
    ctx.api.throwOn(
        'POST', '/chat/message', const SocketException('offline'));
    _sendText(ctx);
    await pumpUntil(tester, () => _posts(ctx).isNotEmpty);
    await settle(tester);
    expect(await _pending(tester, ctx), hasLength(1));
    final before = _posts(ctx).length;
    ctx.api.on('POST', '/chat/message',
        FakeResponse.json({'messageId': 'server-msg'}));
    await _flush(tester, ctx);
    expect(_posts(ctx), hasLength(before + 1));
    expect(await _pending(tester, ctx), isEmpty);
  }, setUpApi: (api) => api.registerSendDefaults());

  chatTestWidgets('image: a flush during the upload does not send it again',
      (tester, ctx) async {
    await _seed(tester, ctx);
    ctx.page
        .sendImage(
          conversationId: kDirectConversationId,
          userId: kOpponentId,
          webMediaModel: _image(),
        )
        .ignore();
    await pumpUntil(
        tester, () => ctx.api.requestsTo('/upload', method: 'PUT').isNotEmpty);
    await _flush(tester, ctx);
    await _expectSentOnce(tester, ctx);
    expect(ctx.api.requestsTo('/upload', method: 'PUT'), hasLength(1));
  }, setUpApi: _slowUpload);

  chatTestWidgets('picked media: held from the first row to its upload',
      (tester, ctx) async {
    await _seed(tester, ctx);
    ctx.page
      ..webMedia.assignAll([_image()])
      ..sendMediaWeb();
    await pumpUntil(
        tester, () => ctx.api.requestsTo('/upload', method: 'PUT').isNotEmpty);
    await _flush(tester, ctx);
    await _expectSentOnce(tester, ctx);
  }, setUpApi: _slowUpload);

  chatTestWidgets('image: a cancelled upload is not sent by a waiting flush',
      (tester, ctx) async {
    await _seed(tester, ctx);
    ctx.page
        .sendImage(
          conversationId: kDirectConversationId,
          userId: kOpponentId,
          webMediaModel: _image(),
        )
        .ignore();
    await pumpUntil(
        tester, () => ctx.api.requestsTo('/upload', method: 'PUT').isNotEmpty);
    await _flush(tester, ctx);
    IsmChatUploads.cancel(ctx.page.messages.last.sentAt);
    await settle(tester, rounds: 25);
    expect(_posts(ctx), isEmpty);
    expect(await _pending(tester, ctx), isEmpty);
  }, setUpApi: _slowUpload);

  chatTestWidgets('location: a flush during the send does not post it again',
      (tester, ctx) async {
    await _seed(tester, ctx);
    ctx.page.sendLocation(
      latitude: 12.97,
      longitude: 77.59,
      placeId: 'place-1',
      locationName: 'Office',
      locationSubName: 'MG Road',
      conversationId: kDirectConversationId,
      userId: kOpponentId,
    );
    await pumpUntil(tester, () => _posts(ctx).isNotEmpty);
    await _flush(tester, ctx);
    await _expectSentOnce(tester, ctx);
  }, setUpApi: _slowPost);

  chatTestWidgets('thread reply: a flush during the send does not post again',
      (tester, ctx) async {
    IsmChatConfig.threadsEnabled = true;
    addTearDown(() => IsmChatConfig.threadsEnabled = false);
    await _seed(tester, ctx);
    final thread = Get.put(
      IsmChatThreadController(
        IsmChatThreadViewModel(
          IsmChatThreadRepository(apiWrapper: ctx.api.wrapper()),
        ),
      ),
    );
    await drive(
      tester,
      () => thread.openThread(
        root: message(messageId: 'root-1'),
        conversation: ctx.page.conversation,
      ),
    );
    thread.sendReply(text: 'reply').ignore();
    await pumpUntil(tester, () => _posts(ctx).isNotEmpty);
    await _flush(tester, ctx);
    await _expectSentOnce(tester, ctx);
  }, setUpApi: _slowPost);
}
