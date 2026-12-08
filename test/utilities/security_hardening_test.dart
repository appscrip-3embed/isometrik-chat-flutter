import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/test_bootstrap.dart';

void main() {
  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  group('IsmChatUtility.safeFileName', () {
    test('keeps only the last path segment', () {
      expect(
        IsmChatUtility.safeFileName('../../Library/Preferences/x.plist'),
        'x.plist',
      );
      expect(IsmChatUtility.safeFileName(r'..\..\evil.dll'), 'evil.dll');
    });

    test('strips leading dots and reserved characters', () {
      expect(IsmChatUtility.safeFileName('.hidden'), 'hidden');
      expect(IsmChatUtility.safeFileName('a:b*c?.pdf'), 'a_b_c_.pdf');
      expect(IsmChatUtility.safeFileName('bad\u0000name.txt'), 'bad_name.txt');
    });

    test('falls back when nothing usable is left', () {
      expect(IsmChatUtility.safeFileName('..'), 'file');
      expect(IsmChatUtility.safeFileName('a/', fallback: 'doc.pdf'), 'doc.pdf');
      expect(IsmChatUtility.safeFileName('', fallback: ''), 'file');
    });

    test('caps the length and keeps the extension', () {
      final safe = IsmChatUtility.safeFileName('${'a' * 300}.pdf');
      expect(safe.length, 120);
      expect(safe, endsWith('.pdf'));
    });
  });

  group('IsmChatUtility.resolveSaveFileName', () {
    test('never returns a path', () {
      expect(
        IsmChatUtility.resolveSaveFileName(
          fileName: '../../Library/chat_conversation.hive',
          url: 'https://cdn.test/a.pdf',
        ),
        'chat_conversation.hive',
      );
      expect(
        IsmChatUtility.resolveSaveFileName(
          fileName: '/data/user/0/app/files/x.db',
          url: '',
        ),
        'x.db',
      );
    });

    test('keeps the old priority: name, then URL, then a generic name', () {
      expect(
        IsmChatUtility.resolveSaveFileName(fileName: ' report.pdf ', url: ''),
        'report.pdf',
      );
      expect(
        IsmChatUtility.resolveSaveFileName(
          fileName: '',
          url: 'https://cdn.test/media/photo.jpg',
        ),
        'photo.jpg',
      );
      expect(
        IsmChatUtility.resolveSaveFileName(
          fileName: '..',
          url: '',
          extension: 'MP4',
        ),
        'file.mp4',
      );
    });
  });

  group('IsmChatUtility.isMapServiceLink', () {
    test('accepts map services over http(s)', () {
      for (final link in [
        'https://maps.google.com/?q=1,2',
        'https://www.google.com/maps/search/?api=1&query=1,2',
        'https://google.com/maps',
        'https://maps.app.goo.gl/abc',
        'https://maps.apple.com/?ll=1,2',
        'https://www.openstreetmap.org/#map=5/1/2',
      ]) {
        expect(
          IsmChatUtility.isMapServiceLink(Uri.parse(link)),
          isTrue,
          reason: link,
        );
      }
    });

    test('rejects other schemes, look-alike hosts and redirects', () {
      for (final link in [
        'javascript:alert(1)',
        'intent://maps.google.com#Intent;end',
        'tel:123',
        'file:///etc/passwd',
        'https://evil.test/maps',
        'https://maps.google.com.evil.test/',
        'https://www.google.com/url?q=https://evil.test',
        'https://www.google.com/mapsevil',
      ]) {
        expect(
          IsmChatUtility.isMapServiceLink(Uri.parse(link)),
          isFalse,
          reason: link,
        );
      }
    });
  });

  group('IsmChatUtility.locationMessageUri', () {
    IsmChatMessageModel location({
      String body = '',
      String? mediaUrl,
      double? lat,
      double? lng,
    }) =>
        IsmChatMessageModel(
          body: body,
          customType: IsmChatCustomMessageType.location,
          sentAt: 1,
          sentByMe: false,
          attachments: [
            AttachmentModel(
              attachmentType: IsmChatMediaType.location,
              mediaUrl: mediaUrl,
              latitude: lat,
              longitude: lng,
            ),
          ],
        );

    test('opens a map link sent in the message', () {
      const link = 'https://maps.google.com/?q=12.9,77.6';
      expect(
        IsmChatUtility.locationMessageUri(location(body: link)),
        Uri.parse(link),
      );
    });

    test('ignores a non-map link and uses the coordinates', () {
      final uri = IsmChatUtility.locationMessageUri(
        location(body: 'https://evil.test/login', lat: 12.9, lng: 77.6),
      );
      expect(uri?.host, 'www.google.com');
      expect(uri?.path, '/maps/search/');
      expect(uri?.queryParameters['query'], '12.9,77.6');
    });

    test('returns null without a link or usable coordinates', () {
      expect(IsmChatUtility.locationMessageUri(location()), isNull);
      expect(
        IsmChatUtility.locationMessageUri(location(lat: 0, lng: 0)),
        isNull,
      );
      expect(
        IsmChatUtility.locationMessageUri(location(lat: 91, lng: 10)),
        isNull,
      );
      expect(
        IsmChatUtility.locationMessageUri(
          location(body: 'javascript:alert(1)'),
        ),
        isNull,
      );
    });
  });

  group('IsmChatMqttConfig.useTls', () {
    test('defaults to TLS on the standard secure port only', () {
      expect(
        const IsmChatMqttConfig(hostName: 'broker.test', port: 8883).useTls,
        isTrue,
      );
      expect(
        const IsmChatMqttConfig(hostName: 'broker.test', port: 1883).useTls,
        isFalse,
      );
    });

    test('an explicit choice wins over the port', () {
      expect(
        const IsmChatMqttConfig(
          hostName: 'broker.test',
          port: 2086,
          secure: true,
        ).useTls,
        isTrue,
      );
      expect(
        const IsmChatMqttConfig(
          hostName: 'broker.test',
          port: 8883,
          secure: false,
        ).useTls,
        isFalse,
      );
    });
  });

  test('IsmChatProjectConfig.toString does not print secrets', () {
    final text = kProjectConfig.toString();
    for (final secret in ['app-secret', 'user-secret', 'maps-key']) {
      expect(text, isNot(contains(secret)));
    }
    expect(text, contains('licenseKey: <redacted>'));
    expect(text, contains('projectId: project'));
  });

  test('IsmChatAPI endpoints follow the configured base URL', () {
    expect(IsmChatAPI.user, '$kTestBaseUrl/chat/user');
    final config = IsmChatConfig.communicationConfig;
    IsmChatConfig.communicationConfig = IsmChatCommunicationConfig(
      userConfig: config.userConfig,
      projectConfig: const IsmChatProjectConfig(
        accountId: 'acc',
        appSecret: 'app-secret',
        userSecret: 'user-secret',
        keySetId: 'key-set',
        licenseKey: 'license',
        projectId: 'project',
        deviceId: 'device-1',
        chatApisBaseUrl: 'https://other.test',
      ),
    );
    expect(IsmChatAPI.user, 'https://other.test/chat/user');
    expect(IsmChatAPI.updateUsers, 'https://other.test/chat/user');
  });
}
