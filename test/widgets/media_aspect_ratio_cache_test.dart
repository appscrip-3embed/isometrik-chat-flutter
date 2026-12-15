// A fresh copy of a media bubble (long-press Hero flight / focus menu, a row
// scrolled back into view) must start at the size an earlier copy measured,
// not the default frame. Resizing it after the first frame caused a flicker.

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/media_aspect_ratio_cache.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';

/// Encodes a [width] x [height] PNG (needs real async: wrap in runAsync).
Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF2196F3),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  group('IsmChatMediaAspectRatioCache', () {
    setUp(IsmChatMediaAspectRatioCache.clear);

    test('stores by source and by bytes identity', () {
      final bytes = Uint8List.fromList([1, 2, 3]);
      IsmChatMediaAspectRatioCache.store(2, bytes: bytes, source: 'https://a');
      expect(IsmChatMediaAspectRatioCache.lookup(source: 'https://a'), 2);
      expect(IsmChatMediaAspectRatioCache.lookup(bytes: bytes), 2);
      // Equal content, different instance: identity only.
      expect(
        IsmChatMediaAspectRatioCache.lookup(
          bytes: Uint8List.fromList([1, 2, 3]),
        ),
        isNull,
      );
    });

    test('ignores invalid ratios and inline-data sources', () {
      IsmChatMediaAspectRatioCache.store(0, source: 'https://zero');
      IsmChatMediaAspectRatioCache.store(double.nan, source: 'https://nan');
      final inline = 'x' * (IsmChatMediaAspectRatioCache.maxSourceLength + 1);
      IsmChatMediaAspectRatioCache.store(1.5, source: inline);
      expect(
          IsmChatMediaAspectRatioCache.lookup(source: 'https://zero'), isNull);
      expect(
          IsmChatMediaAspectRatioCache.lookup(source: 'https://nan'), isNull);
      expect(IsmChatMediaAspectRatioCache.lookup(source: inline), isNull);
    });

    test('evicts least recently used past maxEntries', () {
      const max = IsmChatMediaAspectRatioCache.maxEntries;
      for (var i = 0; i < max; i++) {
        IsmChatMediaAspectRatioCache.store(1, source: 's$i');
      }
      // Touch s0 so s1 is now the oldest.
      expect(IsmChatMediaAspectRatioCache.lookup(source: 's0'), 1);
      IsmChatMediaAspectRatioCache.store(1, source: 'new');
      expect(IsmChatMediaAspectRatioCache.lookup(source: 's0'), 1);
      expect(IsmChatMediaAspectRatioCache.lookup(source: 's1'), isNull);
      expect(IsmChatMediaAspectRatioCache.lookup(source: 'new'), 1);
    });
  });

  testWidgets(
      'a fresh image bubble starts at the measured size (no resize flicker)',
      (tester) async {
    configureChatSdk();
    addTearDown(resetChatSdk);
    IsmChatMediaAspectRatioCache.clear();

    final png = (await tester.runAsync(() => _png(400, 100)))!;
    // No mediaWidth / mediaHeight: the bubble has to measure the bytes.
    final msg = message(
      customType: IsmChatCustomMessageType.image,
      attachments: [
        attachment(IsmChatMediaType.image).copyWith(bytes: png, mediaUrl: ''),
      ],
    );
    expect(msg.attachments!.first.mediaAspectRatio, isNull);

    Widget bubble(int copy) => Center(
          child: IsmChatImageMessage(msg, key: ValueKey(copy)),
        );
    Size bubbleSize() => tester.getSize(find.byType(IsmChatImageMessage));

    await pumpChatHost(tester, child: bubble(1));
    final unmeasured = bubbleSize();

    // Let the codec measure the bytes, then rebuild with the result.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    final measured = bubbleSize();
    expect(measured, isNot(unmeasured), reason: '4:1 image is not square');

    // A new State, as the long-press Hero flight / focus menu builds: its
    // very first frame must already be the measured size.
    await pumpChatHost(tester, child: bubble(2));
    expect(bubbleSize(), measured);
  });
}
