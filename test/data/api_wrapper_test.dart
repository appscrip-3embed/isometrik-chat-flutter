import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/test_bootstrap.dart';

/// Covers every HTTP verb, every status-code branch of `_processResponse`,
/// the timeout branch and the loader branch of [IsmChatApiWrapper].
void main() {
  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  const url = '$kTestBaseUrl/endpoint';
  const headers = {'k': 'v'};

  Future<IsmChatResponseModel> call(
    IsmChatApiWrapper wrapper,
    String verb, {
    bool showLoader = false,
    bool forAwsUpload = false,
  }) =>
      switch (verb) {
        'GET' => wrapper.get(url, headers: headers, showLoader: showLoader),
        'POST' => wrapper.post(url,
            payload: {'a': 1}, headers: headers, showLoader: showLoader),
        'PUT' => wrapper.put(url,
            payload: forAwsUpload ? 'raw-bytes' : {'a': 1},
            headers: headers,
            showLoader: showLoader,
            forAwsUpload: forAwsUpload),
        'PATCH' => wrapper.patch(url,
            payload: {'a': 1}, headers: headers, showLoader: showLoader),
        'DELETE' => wrapper.delete(url,
            payload: {'a': 1}, headers: headers, showLoader: showLoader),
        _ => throw ArgumentError(verb),
      };

  const verbs = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'];

  group('success responses', () {
    for (final verb in verbs) {
      test('$verb 200 returns body without error', () async {
        final api = FakeChatApi()
          ..on(verb, '/endpoint', FakeResponse.json({'ok': true}));
        final res = await call(api.wrapper(), verb);
        expect(res.hasError, isFalse);
        expect(res.errorCode, 200);
        expect(res.data, '{"ok":true}');
        expect(api.requests.single.method, verb);
        expect(api.requests.single.headers['k'], 'v');
        if (verb != 'GET') {
          expect(api.requests.single.json, {'a': 1});
        }
      });
    }

    for (final status in [201, 202, 203, 205, 208]) {
      test('status $status is treated as success', () async {
        final api = FakeChatApi()
          ..on('GET', '/endpoint', FakeResponse('body', status: status));
        final res = await call(api.wrapper(), 'GET');
        expect(res.hasError, isFalse);
        expect(res.data, 'body');
      });
    }

    test('204 returns empty json object', () async {
      final api = FakeChatApi()
        ..on('GET', '/endpoint', const FakeResponse('', status: 204));
      final res = await call(api.wrapper(), 'GET');
      expect(res.hasError, isFalse);
      expect(res.data, '{}');
      expect(res.errorCode, 204);
    });

    test('PUT forAwsUpload sends the raw payload (not JSON encoded)',
        () async {
      final api = FakeChatApi();
      await call(api.wrapper(), 'PUT', forAwsUpload: true);
      expect(api.requests.single.body, 'raw-bytes');
    });
  });

  group('error responses', () {
    for (final status in [400, 401, 404, 406, 409, 422, 500, 503, 522, 418]) {
      test('status $status sets hasError and calls chatInvalidate', () async {
        IsmChatResponseModel? invalidated;
        String? invalidatedUrl;
        IsmChatConfig.chatInvalidate = (res, apiUrl) {
          invalidated = res;
          invalidatedUrl = apiUrl;
        };
        final api = FakeChatApi()
          ..on('GET', '/endpoint',
              FakeResponse('{"error":"x"}', status: status));
        final res = await call(api.wrapper(), 'GET');
        expect(res.hasError, isTrue);
        expect(res.errorCode, status);
        expect(invalidated?.errorCode, status);
        expect(invalidatedUrl, url);
      });
    }
  });

  group('timeout', () {
    for (final verb in verbs) {
      test('$verb returns errorCode 1000 when the request times out',
          () async {
        final api = FakeChatApi()
          ..on(
            verb,
            '/endpoint',
            const FakeResponse('{}', delay: Duration(milliseconds: 200)),
          );
        final res = await call(
          api.wrapper(timeout: const Duration(milliseconds: 10)),
          verb,
        );
        expect(res.hasError, isTrue);
        expect(res.errorCode, 1000);
        expect(res.data, contains('timed out'));
      });
    }
  });

  group('loader', () {
    for (final verb in verbs) {
      testWidgets('$verb shows and closes the loader', (tester) async {
        await pumpChatHost(tester);
        final api = FakeChatApi();
        await tester.runAsync(() => call(api.wrapper(), verb, showLoader: true));
        await tester.pumpAndSettle();
        expect(IsmChatUtility.isLoading, isFalse);
      });

      testWidgets('$verb closes the loader on timeout', (tester) async {
        await pumpChatHost(tester);
        final api = FakeChatApi()
          ..on(verb, '/endpoint',
              const FakeResponse('{}', delay: Duration(milliseconds: 100)));
        final res = await tester.runAsync(() => call(
              api.wrapper(timeout: const Duration(milliseconds: 5)),
              verb,
              showLoader: true,
            ));
        await tester.pumpAndSettle();
        expect(res?.errorCode, 1000);
        expect(IsmChatUtility.isLoading, isFalse);
      });
    }
  });

  group('network error', () {
    for (final verb in verbs) {
      // Repositories and the offline queue treat a throw as "never reached
      // the server" (keep pending), so the error must still propagate.
      test('$verb rethrows the transport error', () async {
        final api = FakeChatApi()
          ..throwOn(verb, '/endpoint', http.ClientException('offline'));
        await expectLater(
          call(api.wrapper(), verb),
          throwsA(isA<http.ClientException>()),
        );
      });

      // The loader is not dismissible; leaving it up locked the whole UI.
      testWidgets('$verb closes the loader on a network error', (tester) async {
        await pumpChatHost(tester);
        final api = FakeChatApi()
          ..throwOn(verb, '/endpoint', http.ClientException('offline'));
        await tester.runAsync(() async {
          try {
            await call(api.wrapper(), verb, showLoader: true);
          } on http.ClientException catch (_) {}
        });
        await tester.pumpAndSettle();
        expect(IsmChatUtility.isLoading, isFalse);
      });
    }
  });

  group('onEvent', () {
    late List<IsmChatSdkEvent> events;
    setUp(() {
      events = [];
      IsmChatConfig.onEvent = events.add;
    });

    for (final verb in verbs) {
      test('$verb success emits api_result with path-only endpoint',
          () async {
        final api = FakeChatApi()
          ..on(verb, '/endpoint', FakeResponse.json({'ok': true}));
        await api.wrapper().get(
              '$url?conversationId=c1&searchTag=secret',
              headers: headers,
            );
        await call(api.wrapper(), verb);
        expect(events, hasLength(2));
        for (final e in events) {
          expect(e.source, IsmChatEventSource.api);
          expect(e.name, 'api_result');
          expect(e.isError, isFalse);
          expect(e.endpoint, '/endpoint');
          expect(e.statusCode, 200);
          expect(e.durationMs, isNotNull);
          expect(e.errorType, isNull);
        }
        expect(events.last.method, verb);
      });
    }

    test('4xx and 5xx set errorType and still call chatInvalidate', () async {
      var invalidations = 0;
      IsmChatConfig.chatInvalidate = (_, __) => invalidations++;
      final api = FakeChatApi()
        ..on('GET', '/four', const FakeResponse('{}', status: 404))
        ..on('GET', '/five', const FakeResponse('{}', status: 503));
      await api.wrapper().get('$kTestBaseUrl/four', headers: headers);
      await api.wrapper().get('$kTestBaseUrl/five', headers: headers);
      expect(events.map((e) => e.errorType), [
        IsmChatEventErrorType.http4xx,
        IsmChatEventErrorType.http5xx,
      ]);
      expect(events.every((e) => e.isError), isTrue);
      expect(events.map((e) => e.statusCode), [404, 503]);
      expect(invalidations, 2);
    });

    test('timeout emits timeout and does not call chatInvalidate', () async {
      var invalidated = false;
      IsmChatConfig.chatInvalidate = (_, __) => invalidated = true;
      final api = FakeChatApi()
        ..on('GET', '/endpoint',
            const FakeResponse('{}', delay: Duration(milliseconds: 200)));
      final res = await call(
        api.wrapper(timeout: const Duration(milliseconds: 10)),
        'GET',
      );
      expect(res.errorCode, 1000);
      expect(invalidated, isFalse);
      expect(events.single.errorType, IsmChatEventErrorType.timeout);
      expect(events.single.isError, isTrue);
    });

    test('ClientException emits socket and still rethrows', () async {
      final error = http.ClientException(
        'offline',
        Uri.parse('$url?userIdentifier=secret'),
      );
      final api = FakeChatApi()..throwOn('POST', '/endpoint', error);
      await expectLater(
        call(api.wrapper(), 'POST'),
        throwsA(same(error)),
      );
      final e = events.single;
      expect(e.errorType, IsmChatEventErrorType.socket);
      expect(e.method, 'POST');
      expect(e.exception, isA<IsmChatSdkException>());
      expect('${e.toMap()} ${e.exception}', isNot(contains('secret')));
    });

    test('presigned upload is reported as media without the URL', () async {
      final api = FakeChatApi();
      await call(api.wrapper(), 'PUT', forAwsUpload: true);
      final e = events.single;
      expect(e.source, IsmChatEventSource.media);
      expect(e.name, 'media_upload_result');
      expect(e.endpoint, 'presigned_upload');
    });

    test('a throwing onEvent does not break the request', () async {
      IsmChatConfig.onEvent = (_) => throw StateError('host bug');
      final api = FakeChatApi()
        ..on('GET', '/endpoint', FakeResponse.json({'ok': true}));
      final res = await call(api.wrapper(), 'GET');
      expect(res.hasError, isFalse);
    });

    test('no events without a callback', () async {
      IsmChatConfig.onEvent = null;
      final api = FakeChatApi();
      await call(api.wrapper(), 'GET');
      expect(events, isEmpty);
    });
  });

  test('IsmChatConfig.httpClient is used and never closed', () async {
    final api = FakeChatApi()
      ..on('GET', '/endpoint', FakeResponse.json({'host': true}));
    final client = _TrackingClient(api.client);
    IsmChatConfig.httpClient = client;
    final res = await IsmChatApiWrapper().get(url, headers: headers);
    expect(res.data, '{"host":true}');
    expect(api.requests, hasLength(1));
    expect(client.closed, isFalse);
  });

  test('default wrapper creates (and closes) its own client per request',
      () async {
    // `http.Client()` resolves to the zone client inside `runWithClient`,
    // which lets us observe the no-injection path without real network.
    final api = FakeChatApi()
      ..on('GET', '/endpoint', FakeResponse.json({'zone': true}));
    final wrapper = IsmChatApiWrapper();
    expect(wrapper.timeout, const Duration(seconds: 60));
    final res = await http.runWithClient(
      () => wrapper.get(url, headers: headers),
      () => api.client,
    );
    expect(res.data, '{"zone":true}');
  });
}

class _TrackingClient extends http.BaseClient {
  _TrackingClient(this._inner);

  final http.Client _inner;
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request);

  @override
  void close() => closed = true;
}
