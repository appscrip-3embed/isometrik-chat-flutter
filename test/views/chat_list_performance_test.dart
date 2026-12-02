import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/image_decode_size.dart';
import 'package:isometrik_chat_flutter/src/utilities/local_bytes_cache.dart';

import '../helpers/fake_api.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// Scroll-performance guarantees for the chat message list.
void main() {
  chatTestWidgets('a new message keeps the state of rows already built',
      (tester, ctx) async {
    final conv = directConversation();
    final history = [
      for (var i = 1; i <= 20; i++)
        message(body: 'history-$i', sentAt: 1000 + i, sentByMe: i.isEven),
    ];
    await tester.runAsync(() async {
      await ctx.db!.saveConversation(conversation: conv);
      for (final item in history) {
        await ctx.db!.saveMessage(item);
      }
    });
    ctx.conversations
      ..currentConversation = conv
      ..currentConversationId = kDirectConversationId;
    ctx.api.on(
      'GET',
      '/chat/messages',
      FakeResponse.json({'messages': <dynamic>[]}),
    );
    await pumpSdkScreen(tester, child: const IsmChatPageView());
    await pumpUntil(tester, () => !ctx.page.isMessagesLoading);
    seedChatPageForUi(
      ctx.page,
      conversations: ctx.conversations,
      conversation: conv,
      messages: history,
    );
    await settle(tester);

    State<StatefulWidget> rowState(String messageId) => tester.state(
          find.byKey(ValueKey<String>(messageId)),
        );
    final before = rowState('msg-1020');

    // Index 0 is the newest row, so this shifts every index by one.
    ctx.page.messages = [
      ...ctx.page.messages,
      message(body: 'new one', sentAt: 5000, messageId: 'msg-new'),
    ];
    await settle(tester);

    expect(find.byKey(const ValueKey<String>('msg-new')), findsOneWidget);
    // Same State object: the row was moved, not torn down and rebuilt.
    expect(identical(rowState('msg-1020'), before), isTrue);
  }, setUpApi: (api) => api.registerSendDefaults());

  group('IsmChatLocalBytesCache', () {
    test('equal content from different strings yields the same bytes', () {
      final a = List<int>.generate(300, (i) => i % 256).toString();
      final b = StringBuffer(a).toString();
      final first = IsmChatLocalBytesCache.decode(a);
      final second = IsmChatLocalBytesCache.decode(b);
      expect(first, isA<Uint8List>());
      expect(first.length, 300);
      // MemoryImage compares bytes by identity: this is what keeps the
      // image cache warm across rebuilds.
      expect(identical(first, second), isTrue);
    });

    test('empty and invalid input give empty bytes', () {
      expect(IsmChatLocalBytesCache.decode(''), isEmpty);
      expect(IsmChatLocalBytesCache.decode('null'), isEmpty);
      expect(IsmChatLocalBytesCache.decode('not bytes'), isEmpty);
    });
  });

  testWidgets('cover decode width follows frame, ratio and pixel ratio',
      (tester) async {
    int? width;
    int? wide;
    int? unknown;
    int? invalid;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 3),
        child: Builder(
          builder: (context) {
            const frame = Size(200, 150);
            width = IsmChatImageDecodeSize.cover(
              context,
              frame,
              imageAspectRatio: 0.75,
            );
            wide = IsmChatImageDecodeSize.cover(
              context,
              frame,
              imageAspectRatio: 2,
            );
            unknown = IsmChatImageDecodeSize.cover(context, frame);
            invalid = IsmChatImageDecodeSize.cover(
              context,
              const Size(double.infinity, 10),
            );
            return const SizedBox();
          },
        ),
      ),
    );
    // Portrait image in a landscape frame: the frame width decides.
    expect(width, 600);
    // Wide image: cover fills the height, so width = 150 * 2 logical px.
    expect(wide, 900);
    // Unknown ratio: twice the larger frame side.
    expect(unknown, 1200);
    expect(invalid, isNull);
  });
}
