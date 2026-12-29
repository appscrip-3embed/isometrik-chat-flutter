import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/test_bootstrap.dart';

void main() {
  late IsmChatMqttController mqtt;

  setUp(() {
    configureChatSdk();
    mqtt = Get.put(
      IsmChatMqttController(
        IsmChatMqttViewModel(
          IsmChatMqttRepository(apiWrapper: FakeChatApi().wrapper()),
        ),
      ),
    );
    mqtt.userConfig = IsmChatConfig.communicationConfig.userConfig;
    mqtt.projectConfig = IsmChatConfig.communicationConfig.projectConfig;
  });
  tearDown(() async {
    IsmChatConfig.showNotification = null;
    await resetChatSdk();
  });

  Future<(String, String)> alertFor(
    WidgetTester tester,
    Map<String, dynamic> fields,
  ) async {
    await pumpChatHost(tester);
    final alerts = <(String, String)>[];
    IsmChatConfig.showNotification = (title, body, data) =>
        alerts.add((title, body));
    await mqtt.handleLocalNotification(
      IsmChatMessageModel.fromMap({
        'conversationId': 'conv-1',
        'conversationTitle': 'Group',
        'messageId': 'm1',
        'body': 'the body',
        'sentAt': 1,
        'senderInfo': {'userId': kOpponentId, 'userName': kOpponentName},
        ...fields,
      }),
    );
    return alerts.single;
  }

  testWidgets('uses the MQTT notification title and body first', (
    tester,
  ) async {
    expect(
      await alertFor(tester, {
        'notificationTitle': 'MQTT title',
        'notificationBody': 'MQTT body',
      }),
      ('MQTT title', 'MQTT body'),
    );
  });

  testWidgets('falls back when the MQTT title and body are empty', (
    tester,
  ) async {
    expect(await alertFor(tester, {}), ('Group', 'the body'));
  });

  testWidgets('encrypted message shows the MQTT preview', (tester) async {
    expect(
      await alertFor(tester, {
        'encrypted': true,
        'notificationBody': 'Hello from...',
      }),
      ('Group', 'Hello from...'),
    );
  });

  testWidgets('document never shows the file name', (tester) async {
    expect(
      await alertFor(tester, {
        'body': 'report.pdf',
        'notificationBody': 'report.pdf',
        'attachments': [
          {'name': 'report.pdf', 'extension': 'pdf'},
        ],
      }),
      ('Group', IsmChatStrings.document),
    );
  });
}
