import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/push_token_manager.dart';

import '../helpers/fake_api.dart';
import '../helpers/test_bootstrap.dart';

const _one = '/chat/push/device-token';
const _all = '/chat/push/device-tokens';

/// A 163-character FCM-shaped token.
final _fcm = 'dXk2:APA91b${'x' * 152}';

void main() {
  late FakeChatApi api;
  late bool sessionOpen;
  late IsmChatPushTokenManager manager;

  setUp(() {
    configureChatSdk();
    api = FakeChatApi();
    api.on('POST', _one, FakeResponse.json(const {'msg': 'ok'}));
    api.on('DELETE', _one, FakeResponse.json(const {'msg': 'ok'}));
    api.on('DELETE', _all, FakeResponse.json(const {'msg': 'ok'}));
    sessionOpen = true;
    manager = IsmChatPushTokenManager(
      repository: IsmChatPushRepository(apiWrapper: api.wrapper()),
      isSessionOpen: () => sessionOpen,
      logoutTimeout: const Duration(milliseconds: 300),
    );
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await resetChatSdk();
  });

  List<RecordedRequest> posts() => api.requestsForPath(_one, method: 'POST');
  List<RecordedRequest> deletes() =>
      api.requestsForPath(_one, method: 'DELETE');

  test('register sends platform, deviceId and sdkVersion', () async {
    expect(await manager.register(_fcm, appVersion: ' 2.3.0 '), isTrue);
    expect(posts().single.json, {
      'token': _fcm,
      'platform': 'android',
      'deviceId': kProjectConfig.deviceId,
      'appVersion': '2.3.0',
      'sdkVersion': IsmChatConstants.sdkVersion,
    });
  });

  test('ios platform is reported as ios', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await manager.register(_fcm, appVersion: '1');
    expect(posts().single.json['platform'], 'ios');
  });

  test(
    'the same token twice sends one request, a new token sends again',
    () async {
      await Future.wait([
        manager.register(_fcm, appVersion: '1'),
        manager.register(_fcm, appVersion: '1'),
      ]);
      expect(await manager.register(_fcm, appVersion: '1'), isTrue);
      expect(posts(), hasLength(1));
      await manager.register('${_fcm}2', appVersion: '1');
      expect(posts(), hasLength(2));
    },
  );

  test('a failed registration is retried on the next call', () async {
    api.on('POST', _one, const FakeResponse('{}', status: 500));
    expect(await manager.register(_fcm, appVersion: '1'), isFalse);
    api.on('POST', _one, FakeResponse.json(const {'msg': 'ok'}));
    expect(await manager.register(_fcm, appVersion: '1'), isTrue);
    expect(posts(), hasLength(2));
  });

  test('skips without a request when it cannot be registered', () async {
    sessionOpen = false;
    expect(await manager.register(_fcm, appVersion: '1'), isFalse);
    sessionOpen = true;
    expect(await manager.register('  ', appVersion: '1'), isFalse);
    // An APNs device token.
    expect(await manager.register('a1' * 32, appVersion: '1'), isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(await manager.register(_fcm, appVersion: '1'), isFalse);
    expect(api.requests, isEmpty);
  });

  test(
    'logout deletes this device after a registration still in flight',
    () async {
      final order = <String>[];
      api.onDynamic('POST', _one, (_) {
        order.add('POST');
        return FakeResponse.json(const {
          'msg': 'ok',
        }, delay: const Duration(milliseconds: 50));
      });
      api.onDynamic('DELETE', _one, (_) {
        order.add('DELETE');
        return FakeResponse.json(const {'msg': 'ok'});
      });
      unawaited(manager.register(_fcm, appVersion: '1'));
      await manager.unregisterForLogout();
      expect(order, ['POST', 'DELETE']);
      expect(
        deletes().single.url.queryParameters['deviceId'],
        kProjectConfig.deviceId,
      );
      // Forgotten: the next login registers again.
      await manager.register(_fcm, appVersion: '1');
      expect(posts(), hasLength(2));
    },
  );

  test('logout does not wait past the timeout when the server hangs', () async {
    api.on(
      'DELETE',
      _one,
      FakeResponse.json(const {}, delay: const Duration(seconds: 3)),
    );
    final watch = Stopwatch()..start();
    await manager.unregisterForLogout();
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('logout never throws when offline', () async {
    api.throwOn('DELETE', _one, const SocketException('offline'));
    await manager.unregisterForLogout();
  });

  test('unregisterAll forgets this device so it registers again', () async {
    await manager.register(_fcm, appVersion: '1');
    expect(await manager.unregisterAll(), isTrue);
    expect(api.requestsForPath(_all, method: 'DELETE'), hasLength(1));
    await manager.register(_fcm, appVersion: '1');
    expect(posts(), hasLength(2));
  });
}
