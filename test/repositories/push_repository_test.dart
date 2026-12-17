import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/test_bootstrap.dart';

const _one = '/chat/push/device-token';
const _all = '/chat/push/device-tokens';

void main() {
  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  group('IsmChatPushRepository', () {
    late FakeChatApi api;
    late IsmChatPushRepository repo;
    late List<String> invalidated;

    setUp(() {
      api = FakeChatApi();
      repo = IsmChatPushRepository(apiWrapper: api.wrapper());
      invalidated = [];
      IsmChatConfig.chatInvalidate = (_, url) => invalidated.add(url);
    });

    test('registerDeviceToken posts the body with user auth headers', () async {
      api.on('POST', _one, FakeResponse.json(const {'msg': 'ok'}));
      final ok = await repo.registerDeviceToken(
        token: 'fcm-token',
        platform: 'android',
        deviceId: 'device-1',
        appVersion: '2.3.0',
        sdkVersion: '1.0.0',
      );
      expect(ok, isTrue);
      final req = api.requestsForPath(_one, method: 'POST').single;
      expect(req.json, {
        'token': 'fcm-token',
        'platform': 'android',
        'deviceId': 'device-1',
        'appVersion': '2.3.0',
        'sdkVersion': '1.0.0',
      });
      expect(req.headers['userToken'], 'user-token');
      expect(req.headers['licenseKey'], isNotEmpty);
      expect(req.headers['appSecret'], isNotEmpty);
    });

    test(
      'a refused registration is false and does not call chatInvalidate',
      () async {
        api.on('POST', _one, const FakeResponse('{}', status: 401));
        final ok = await repo.registerDeviceToken(
          token: 't',
          platform: 'ios',
          deviceId: 'd',
          appVersion: '1',
          sdkVersion: '1',
        );
        expect(ok, isFalse);
        expect(invalidated, isEmpty);
      },
    );

    test('a network error is false', () async {
      api.throwOn('POST', _one, const SocketException('offline'));
      expect(
        await repo.registerDeviceToken(
          token: 't',
          platform: 'ios',
          deviceId: 'd',
          appVersion: '1',
          sdkVersion: '1',
        ),
        isFalse,
      );
    });

    test('unregisterDeviceToken sends deviceId as a query parameter', () async {
      api.on('DELETE', _one, FakeResponse.json(const {'msg': 'ok'}));
      expect(await repo.unregisterDeviceToken('device 1'), isTrue);
      final req = api.requestsForPath(_one, method: 'DELETE').single;
      expect(req.url.queryParameters['deviceId'], 'device 1');
    });

    test(
      'unregisterDeviceToken treats 404 (nothing registered) as done',
      () async {
        api.on('DELETE', _one, const FakeResponse('{}', status: 404));
        expect(await repo.unregisterDeviceToken('device-1'), isTrue);
        expect(invalidated, isEmpty);
      },
    );

    test('unregisterAllDeviceTokens deletes every device', () async {
      api.on('DELETE', _all, FakeResponse.json(const {'msg': 'ok'}));
      expect(await repo.unregisterAllDeviceTokens(), isTrue);
      expect(api.requestsForPath(_all, method: 'DELETE'), hasLength(1));
    });

    test('getDeviceTokens parses the list and marks this device', () async {
      api.on(
        'GET',
        _all,
        FakeResponse.json(const {
          'data': [
            {
              'deviceId': 'device-1',
              'platform': 'android',
              'token': 'abcd****wxyz',
              'appVersion': '2.3.0',
              'sdkVersion': '1.0.0',
              'createdAt': 1765800000000,
              'updatedAt': '2026-12-15T10:00:00Z',
            },
            {'deviceId': 'other', 'platform': 'ios'},
            'not-an-object',
          ],
        }),
      );
      final devices = await repo.getDeviceTokens();
      expect(devices, hasLength(2));
      final mine = devices!.first;
      expect(mine.isCurrentDevice, isTrue);
      expect(mine.token, 'abcd****wxyz');
      expect(mine.createdAt, isNotNull);
      expect(mine.updatedAt, DateTime.utc(2026, 12, 15, 10));
      expect(devices.last.isCurrentDevice, isFalse);
    });

    test('getDeviceTokens is null on a server error, empty on 404', () async {
      api.on('GET', _all, const FakeResponse('{}', status: 500));
      expect(await repo.getDeviceTokens(), isNull);
      api.on('GET', _all, const FakeResponse('{}', status: 404));
      expect(await repo.getDeviceTokens(), isEmpty);
      expect(invalidated, isEmpty);
    });
  });

  group('IsmChatPushDeviceModel.listFromResponse', () {
    test('reads a bare list, known keys and a nested data object', () {
      expect(
        IsmChatPushDeviceModel.listFromResponse('[{"deviceId":"a"}]'),
        hasLength(1),
      );
      expect(
        IsmChatPushDeviceModel.listFromResponse(const {
          'deviceTokens': [
            {'deviceId': 'a'},
          ],
        }),
        hasLength(1),
      );
      expect(
        IsmChatPushDeviceModel.listFromResponse(const {
          'data': {
            'devices': [
              {'deviceId': 'a', 'maskedToken': 'x…y', 'updatedAt': 1765800000},
            ],
          },
        }).single.token,
        'x…y',
      );
      expect(IsmChatPushDeviceModel.listFromResponse('not json'), isEmpty);
      expect(
        IsmChatPushDeviceModel.listFromResponse(const {'msg': 'x'}),
        isEmpty,
      );
    });
  });

  test('IsmChatConstants.sdkVersion matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(pubspec)![1];
    expect(IsmChatConstants.sdkVersion, version);
  });
}
