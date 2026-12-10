import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Streamed media uploads: what is read, what reaches the server, progress,
/// cancel and a stalled connection. Runs against a real local server, so the
/// socket's pace and aborts are the real ones.
void main() {
  late Directory dir;
  late HttpServer server;
  late http.Client client;
  late List<IsmChatSdkEvent> events;

  /// What the server does with each request; replaced per test.
  late Future<void> Function(HttpRequest request) handle;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ism_upload_');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen((request) => handle(request));
    client = http.Client();
    events = [];
    IsmChatConfig.onEvent = events.add;
  });

  tearDown(() async {
    IsmChatConfig.onEvent = null;
    client.close();
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  String url() => 'http://127.0.0.1:${server.port}/bucket/key?X-Sig=secret';

  Uint8List payload(int length) =>
      Uint8List.fromList(List<int>.generate(length, (i) => i % 251));

  Future<List<int>> collect(Stream<List<int>> stream) async => [
    for (final chunk in await stream.toList()) ...chunk,
  ];

  group('IsmChatUploadBody', () {
    test('bytes are read in chunks, from the start each time', () async {
      final bytes = payload(200 * 1024);
      final body = IsmChatUploadBody.bytes(bytes);
      expect(body.length, bytes.length);
      final chunks = await body.read().toList();
      expect(chunks.length, greaterThan(1));
      expect(await collect(body.read()), bytes);
    });

    test('a file is read from disk; a missing one gives none', () async {
      final file = File('${dir.path}/clip.mp4');
      await file.writeAsBytes(payload(5000));
      final body = await IsmChatUploadBody.file(file.path);
      expect(body?.length, 5000);
      expect(await collect(body!.read()), await file.readAsBytes());

      expect(await IsmChatUploadBody.file('${dir.path}/gone.mp4'), isNull);
      expect(await IsmChatUploadBody.file('https://cdn/x.jpg'), isNull);
      expect(await IsmChatUploadBody.file(''), isNull);
      final empty = File('${dir.path}/empty');
      await empty.create();
      expect(await IsmChatUploadBody.file(empty.path), isNull);
    });
  });

  group('IsmChatApiWrapper.upload', () {
    test('streams a file with its length and reports progress', () async {
      final file = File('${dir.path}/video.mp4');
      final bytes = payload(3 * 1024 * 1024);
      await file.writeAsBytes(bytes);
      final received = <int>[];
      String? contentLength;
      handle = (request) async {
        contentLength = request.headers.value('content-length');
        await request.forEach(received.addAll);
        request.response.statusCode = 200;
        await request.response.close();
      };
      final upload = IsmChatUploads.begin(1);
      final seen = <double>[];
      upload.progress.addListener(() => seen.add(upload.progress.value!));

      final response = await IsmChatApiWrapper(client: client).upload(
        url(),
        (await IsmChatUploadBody.file(file.path))!,
        upload: upload,
      );
      IsmChatUploads.end(upload);

      expect(response.hasError, isFalse);
      expect(response.errorCode, 200);
      expect(contentLength, '${bytes.length}');
      expect(received, bytes);
      expect(seen.length, greaterThan(2));
      expect(seen.last, 1.0);
      for (var i = 1; i < seen.length; i++) {
        expect(seen[i], greaterThanOrEqualTo(seen[i - 1]));
      }
      expect(IsmChatUploads.of(1), isNull);
    });

    test('cancel stops it mid-transfer, without a failure event', () async {
      handle = (request) async {
        // Reads slowly, never answers: only the cancel ends this request.
        await request.listen((_) {}).asFuture<void>().catchError((_) {});
      };
      final upload = IsmChatUploads.begin(2);
      upload.progress.addListener(() {
        if ((upload.progress.value ?? 0) > 0) upload.cancel();
      });

      final response = await IsmChatApiWrapper(client: client)
          .upload(
            url(),
            IsmChatUploadBody.bytes(payload(8 * 1024 * 1024)),
            upload: upload,
          )
          .timeout(const Duration(seconds: 10));
      IsmChatUploads.end(upload);

      expect(response.hasError, isTrue);
      expect(response.errorCode, IsmChatApiWrapper.uploadCancelledCode);
      expect(events.where((e) => e.isError), isEmpty);
    });

    test('a cancelled upload sends nothing', () async {
      var requests = 0;
      handle = (request) async {
        requests++;
        await request.response.close();
      };
      final upload = IsmChatUploads.begin(3)..cancel();
      final response = await IsmChatApiWrapper(
        client: client,
      ).upload(url(), IsmChatUploadBody.bytes(payload(10)), upload: upload);
      IsmChatUploads.end(upload);
      expect(response.errorCode, IsmChatApiWrapper.uploadCancelledCode);
      expect(requests, 0);
    });

    test('a stalled upload gives up after the timeout', () async {
      handle = (request) async {
        // Takes the body, never answers.
        await request.drain<void>();
      };
      final response = await IsmChatApiWrapper(
        client: client,
        timeout: const Duration(milliseconds: 300),
      ).upload(url(), IsmChatUploadBody.bytes(payload(1024)));

      expect(response.hasError, isTrue);
      expect(response.errorCode, 1000);
      final failure = events.singleWhere((e) => e.isError);
      expect(failure.endpoint, 'presigned_upload');
      expect(failure.source, IsmChatEventSource.media);
    });

    test('a slow upload that keeps moving is not cut off', () async {
      handle = (request) async {
        await request.drain<void>();
        await request.response.close();
      };
      final slow = _SlowBody(
        chunks: 6,
        every: const Duration(milliseconds: 100),
      );
      final response = await IsmChatApiWrapper(
        client: client,
        timeout: const Duration(milliseconds: 300),
      ).upload(url(), slow);
      // 600 ms in all, longer than the timeout, but never idle for it.
      expect(response.hasError, isFalse);
    });
  });
}

/// A body that yields a small chunk every [every].
class _SlowBody extends IsmChatUploadBody {
  _SlowBody({required this.chunks, required this.every});

  final int chunks;
  final Duration every;

  @override
  int get length => chunks * 10;

  @override
  Stream<List<int>> read() async* {
    for (var i = 0; i < chunks; i++) {
      await Future<void>.delayed(every);
      yield List<int>.filled(10, i);
    }
  }
}
