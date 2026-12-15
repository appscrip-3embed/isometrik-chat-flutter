import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/src/utilities/pending_media_store.dart';

void main() {
  group('IsmChatPendingMediaStore.durableFileName', () {
    test('uses sentAt, index, and a sanitized file name', () {
      expect(
        IsmChatPendingMediaStore.durableFileName(
          sentAt: 100,
          index: 2,
          nameWithExtension: 'photo:one.jpg',
        ),
        '100_2_photo_one.jpg',
      );
    });

    test('falls back when the name is blank', () {
      expect(
        IsmChatPendingMediaStore.durableFileName(
          sentAt: 1,
          index: 0,
          nameWithExtension: '   ',
        ),
        '1_0_media',
      );
    });
  });

  group('IsmChatPendingMediaStore.hasUploadableBytes', () {
    test('rejects null and empty', () {
      expect(IsmChatPendingMediaStore.hasUploadableBytes(null), isFalse);
      expect(IsmChatPendingMediaStore.hasUploadableBytes(Uint8List(0)), isFalse);
    });

    test('accepts non-empty bytes', () {
      expect(
        IsmChatPendingMediaStore.hasUploadableBytes(Uint8List.fromList([1, 2])),
        isTrue,
      );
    });
  });

  group('IsmChatPendingMediaStore.copyToDurablePath', () {
    test('writes bytes under the pending-media folder with a stable name',
        () async {
      final root = await Directory.systemTemp.createTemp('ism_pending_test_');
      addTearDown(() => root.delete(recursive: true));

      final path = await IsmChatPendingMediaStore.copyToDurablePath(
        bytes: Uint8List.fromList([9, 8, 7]),
        nameWithExtension: 'a.jpg',
        sentAt: 42,
        index: 1,
        directory: root,
      );

      expect(path, endsWith('42_1_a.jpg'));
      expect(File(path).existsSync(), isTrue);
      expect(await File(path).readAsBytes(), [9, 8, 7]);
    });

    test('returns empty when there are no bytes', () async {
      final root = await Directory.systemTemp.createTemp('ism_pending_empty_');
      addTearDown(() => root.delete(recursive: true));

      final path = await IsmChatPendingMediaStore.copyToDurablePath(
        bytes: Uint8List(0),
        nameWithExtension: 'a.jpg',
        sentAt: 1,
        directory: root,
      );
      expect(path, isEmpty);
    });
  });

  group('IsmChatPendingMediaStore.bytesFromSource', () {
    test('prefers stored bytes', () async {
      final stored = Uint8List.fromList([1, 2, 3]);
      final result = await IsmChatPendingMediaStore.bytesFromSource(
        source: '/missing.jpg',
        stored: stored,
      );
      expect(result, stored);
    });

    test('reads a durable file path when stored bytes are empty', () async {
      final root = await Directory.systemTemp.createTemp('ism_pending_read_');
      addTearDown(() => root.delete(recursive: true));
      final file = File('${root.path}/copy.jpg')
        ..writeAsBytesSync([4, 5, 6], flush: true);

      final result = await IsmChatPendingMediaStore.bytesFromSource(
        source: file.path,
      );
      expect(result, [4, 5, 6]);
    });

    test('returns empty when the path is gone', () async {
      final result = await IsmChatPendingMediaStore.bytesFromSource(
        source: '/tmp/ism_pending_media_does_not_exist_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );
      expect(result, isEmpty);
    });

    test('reads the copy after the app folder moved (iOS update)', () async {
      final root = await Directory.systemTemp.createTemp('ism_pending_moved_');
      addTearDown(() => root.delete(recursive: true));
      File('${root.path}/7_0_photo.jpg').writeAsBytesSync([7, 8], flush: true);

      final result = await IsmChatPendingMediaStore.bytesFromSource(
        source: '/old/Application/OLD-UUID/Library/Caches/'
            '${IsmChatPendingMediaStore.folderName}/7_0_photo.jpg',
        directory: root,
      );
      expect(result, [7, 8]);
    });
  });

  group('IsmChatPendingMediaStore.resolveLocalPath', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('ism_pending_resolve_');
    });
    tearDown(() => root.delete(recursive: true));

    test('keeps a path that exists', () async {
      final file = File('${root.path}/here.jpg')..writeAsBytesSync([1]);
      expect(
        await IsmChatPendingMediaStore.resolveLocalPath(
          file.path,
          directory: root,
        ),
        file.path,
      );
    });

    test('finds a moved copy by name in the current folder', () async {
      File('${root.path}/9_0_a.jpg').writeAsBytesSync([1]);
      expect(
        await IsmChatPendingMediaStore.resolveLocalPath(
          '/gone/${IsmChatPendingMediaStore.folderName}/9_0_a.jpg',
          directory: root,
        ),
        '${root.path}/9_0_a.jpg',
      );
    });

    test('leaves a missing path outside the folder unchanged', () async {
      File('${root.path}/b.jpg').writeAsBytesSync([1]);
      const source = '/gone/elsewhere/b.jpg';
      expect(
        await IsmChatPendingMediaStore.resolveLocalPath(
          source,
          directory: root,
        ),
        source,
      );
    });

    test('leaves a moved path unchanged when the copy is gone too', () async {
      final source = '/gone/${IsmChatPendingMediaStore.folderName}/c.jpg';
      expect(
        await IsmChatPendingMediaStore.resolveLocalPath(
          source,
          directory: root,
        ),
        source,
      );
    });

    test('passes empty and byte-string sources through', () async {
      expect(await IsmChatPendingMediaStore.resolveLocalPath(null), isNull);
      expect(await IsmChatPendingMediaStore.resolveLocalPath(''), '');
      expect(await IsmChatPendingMediaStore.resolveLocalPath('[1, 2]'), '[1, 2]');
    });
  });
}
