import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart';

import '../helpers/fake_api.dart';
import '../helpers/test_bootstrap.dart';

/// Covers the `IsmChatConfig.onEvent` plumbing: sanitizing, dedupe, topic
/// hashing, debug-log masking, media downloads and repository events.
void main() {
  late List<IsmChatSdkEvent> events;

  setUp(() {
    configureChatSdk();
    events = [];
    IsmChatConfig.onEvent = events.add;
  });
  tearDown(resetChatSdk);

  group('sanitizeMessage', () {
    test('truncates to 160 characters', () {
      final msg = IsmChatSdkEvents.sanitizeMessage(Exception('x' * 500));
      expect(msg.length, IsmChatSdkEvents.maxMessageLength);
    });

    test('strips URLs', () {
      final msg = IsmChatSdkEvents.sanitizeMessage(
        Exception('failed https://cdn.test/a/b.jpg?sig=secret here'),
      );
      expect(msg, isNot(contains('cdn.test')));
      expect(msg, isNot(contains('secret')));
      expect(msg, contains('<url>'));
    });

    test('ClientException drops the request uri', () {
      final e = http.ClientException(
        'Connection closed',
        Uri.parse('https://api.test/chat/messages?conversationId=c1'),
      );
      final msg = IsmChatSdkEvents.sanitizeMessage(e);
      expect(msg, 'Connection closed');
    });

    test('FormatException drops the source text', () {
      const e = FormatException('Unexpected character', '{"body":"hi secret"');
      final msg = IsmChatSdkEvents.sanitizeMessage(e);
      expect(msg, 'Unexpected character');
      final sanitized = IsmChatSdkEvents.sanitizeException(e);
      expect(sanitized.originalType, 'FormatException');
      expect(sanitized.toString(), isNot(contains('secret')));
    });
  });

  test('errorTypeFor classifies transport errors', () {
    expect(IsmChatSdkEvents.errorTypeFor(TimeoutException('t')),
        IsmChatEventErrorType.timeout);
    expect(IsmChatSdkEvents.errorTypeFor(const SocketException('down')),
        IsmChatEventErrorType.socket);
    expect(IsmChatSdkEvents.errorTypeFor(http.ClientException('x')),
        IsmChatEventErrorType.socket);
    expect(IsmChatSdkEvents.errorTypeFor(StateError('x')),
        IsmChatEventErrorType.exception);
    expect(IsmChatSdkEvents.errorTypeForStatus(404),
        IsmChatEventErrorType.http4xx);
    expect(IsmChatSdkEvents.errorTypeForStatus(503),
        IsmChatEventErrorType.http5xx);
    expect(IsmChatEventErrorType.http4xx.wireName, 'http_4xx');
  });

  test('hashTopic replaces the signed-in user id', () {
    final userId = IsmChatConfig.communicationConfig.userConfig.userId;
    final topic = '/acc/proj/Message/$userId';
    final hashed = IsmChatSdkEvents.hashTopic(topic);
    expect(hashed, isNot(contains(userId)));
    expect(hashed, '/acc/proj/Message/${IsmChatSdkEvents.hashId(userId)}');
    expect(IsmChatSdkEvents.hashId(userId), hasLength(12));
  });

  test('mqtt events hash the topic', () {
    IsmChatSdkEvents.mqtt(
      'mqtt_subscribe_failed',
      isError: true,
      topic: '/a/p/User/u-123',
      topicUserId: 'u-123',
    );
    expect(events.single.source, IsmChatEventSource.mqtt);
    expect(events.single.topic, isNot(contains('u-123')));
  });

  group('repoError', () {
    test('emits repo_error with operation and sanitized exception', () {
      IsmChatSdkEvents.repoError(
        'getChatMessages',
        const FormatException('bad', 'body text'),
        StackTrace.current,
        conversationId: 'c1',
        messageId: '',
      );
      final e = events.single;
      expect(e.name, 'repo_error');
      expect(e.operation, 'getChatMessages');
      expect(e.conversationId, 'c1');
      expect(e.messageId, isNull); // empty ids are dropped
      expect(e.exception, isA<IsmChatSdkException>());
      expect(e.stackTrace, isNotNull);
    });

    test('is skipped when the error was already reported', () {
      final error = http.ClientException('offline');
      IsmChatSdkEvents.markReported(error);
      IsmChatSdkEvents.repoError('op', error, StackTrace.current);
      expect(events, isEmpty);
    });

    test('accepts non-expando errors (thrown strings)', () {
      IsmChatSdkEvents.repoError('op', 'boom', StackTrace.current);
      IsmChatSdkEvents.repoError('op', 'boom', StackTrace.current);
      expect(events, hasLength(2));
    });
  });

  test('a throwing host callback is swallowed', () {
    IsmChatConfig.onEvent = (_) => throw StateError('host bug');
    expect(
      () => IsmChatSdkEvents.internal('x', isError: true),
      returnsNormally,
    );
  });

  test('toMap leaves out exception, stackTrace and nulls', () {
    final map = IsmChatSdkEvent(
      source: IsmChatEventSource.api,
      name: 'api_result',
      isError: true,
      errorType: IsmChatEventErrorType.http5xx,
      exception: const IsmChatSdkException('X', 'y'),
      stackTrace: StackTrace.current,
    ).toMap();
    expect(map, {
      'source': 'api',
      'name': 'api_result',
      'isError': true,
      'errorType': 'http_5xx',
    });
  });

  group('IsmChatLogMasker', () {
    test('masks secret headers, keeps others', () {
      final masked = IsmChatLogMasker.headers({
        'Content-Type': 'application/json',
        'licenseKey': 'lic-1234567890',
        'appSecret': 'secret-abcdef',
        'userToken': 'tok-abcdef',
        'userSecret': 'usersecret',
        'Authorization': 'Bearer xyz123',
      });
      expect(masked['Content-Type'], 'application/json');
      expect(masked['licenseKey'], 'lic-…(14)');
      for (final key in ['appSecret', 'userToken', 'userSecret']) {
        expect(masked[key], contains('…'));
      }
      expect(jsonEncode(masked), isNot(contains('abcdef')));
      expect(jsonEncode(masked), isNot(contains('xyz123')));
    });

    test('masks nested payloads and summarizes bytes', () {
      final masked = IsmChatLogMasker.payload({
        'user': {'password': 'hunter2-long', 'name': 'n'},
        'list': [
          {'accessToken': 'aaaaaaaaaa'}
        ],
        'types': [1, 2],
      });
      expect(jsonEncode(masked), isNot(contains('hunter2')));
      expect(jsonEncode(masked), isNot(contains('aaaaaaaaaa')));
      expect((masked! as Map)['types'], [1, 2]);
      expect(IsmChatLogMasker.payload(Uint8List(2048)), '<2048 bytes>');
    });

    test('masks JSON bodies and leaves other text alone', () {
      expect(
        IsmChatLogMasker.body('{"userToken":"abcdefghij"}'),
        isNot(contains('abcdefghij')),
      );
      expect(IsmChatLogMasker.body('plain text'), 'plain text');
      expect(IsmChatLogMasker.body('{not json'), '{not json');
    });
  });

  group('media download', () {
    late Directory dir;
    late HttpServer server;
    late Future<void> Function(HttpRequest request) handle;
    HttpOverrides? overrides;

    setUp(() async {
      // The test binding answers every request with 400; these talk to a
      // real local server.
      overrides = HttpOverrides.current;
      HttpOverrides.global = null;
      dir = await Directory.systemTemp.createTemp('ism_download_');
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
        ..listen((request) => handle(request));
    });

    tearDown(() async {
      HttpOverrides.global = overrides;
      await server.close(force: true);
      await dir.delete(recursive: true);
    });

    String url() => 'http://127.0.0.1:${server.port}/media/secret.jpg?sig=abc';

    test('streams to the file, with progress, leaving no temp file', () async {
      final bytes = List<int>.generate(300 * 1024, (i) => i % 251);
      handle = (request) async {
        request.response.contentLength = bytes.length;
        for (var i = 0; i < bytes.length; i += 64 * 1024) {
          request.response.add(bytes.sublist(i, min(i + 64 * 1024, bytes.length)));
          await request.response.flush();
        }
        await request.response.close();
      };
      final seen = <int>[];
      final file = await IsmChatMediaHttp.download(
        url(),
        '${dir.path}/photo.jpg',
        onProgress: (received, total) {
          expect(total, bytes.length);
          seen.add(received);
        },
      );
      expect(await file.readAsBytes(), bytes);
      expect(seen.last, bytes.length);
      expect(File('${dir.path}/photo.jpg.part').existsSync(), isFalse);
      expect(events, isEmpty);
    });

    test('a refused download reports its status, without the URL', () async {
      handle = (request) async {
        request.response.statusCode = 403;
        request.response.write('denied');
        await request.response.close();
      };
      await expectLater(
        IsmChatMediaHttp.download(url(), '${dir.path}/photo.jpg'),
        throwsA(isA<http.ClientException>()),
      );
      expect(dir.listSync(), isEmpty);
      final e = events.single;
      expect(e.source, IsmChatEventSource.media);
      expect(e.name, 'media_download_failed');
      expect(e.errorType, IsmChatEventErrorType.http4xx);
      expect(e.statusCode, 403);
      expect(e.endpoint, isNull);
      expect(e.exception, isA<IsmChatSdkException>());
      final dump = '${e.toMap()} ${e.exception}';
      expect(dump, isNot(contains('127.0.0.1')));
      expect(dump, isNot(contains('sig=abc')));
    });

    test('a stalled download times out and leaves nothing', () async {
      handle = (request) async {
        request.response
          ..contentLength = 1000
          ..add(List<int>.filled(10, 1));
        await request.response.flush();
        // Never sends the rest.
      };
      await expectLater(
        IsmChatMediaHttp.download(
          url(),
          '${dir.path}/clip.mp4',
          idleTimeout: const Duration(milliseconds: 300),
        ).timeout(const Duration(seconds: 10)),
        throwsA(isA<TimeoutException>()),
      );
      expect(dir.listSync(), isEmpty);
      expect(events.single.errorType, IsmChatEventErrorType.timeout);
    });

    test('maps timeouts and connection errors', () {
      IsmChatMediaHttp.reportDownloadError(TimeoutException('slow'));
      IsmChatMediaHttp.reportDownloadError(
        const SocketException('refused'),
      );
      expect(events.map((e) => e.errorType), [
        IsmChatEventErrorType.timeout,
        IsmChatEventErrorType.socket,
      ]);
    });
  });

  group('repository events', () {
    test('malformed response emits one repo_error', () async {
      final api = FakeChatApi()
        ..on('GET', '/chat/messages', const FakeResponse('not json'));
      final repo = IsmChatPageRepository(apiWrapper: api.wrapper());
      final result = await repo.getChatMessages(conversationId: 'c1');
      expect(result, isNull);
      final repoEvents = events.where((e) => e.name == 'repo_error');
      expect(repoEvents, hasLength(1));
      expect(repoEvents.single.operation, 'getChatMessages');
      expect(repoEvents.single.conversationId, 'c1');
    });

    test('socket error is reported once, by the API wrapper', () async {
      final api = FakeChatApi()
        ..throwOn('GET', '/chat/messages', http.ClientException('offline'));
      final repo = IsmChatPageRepository(apiWrapper: api.wrapper());
      final result = await repo.getChatMessages(conversationId: 'c1');
      expect(result, isNull);
      expect(events, hasLength(1));
      expect(events.single.name, 'api_result');
      expect(events.single.errorType, IsmChatEventErrorType.socket);
    });
  });
}
