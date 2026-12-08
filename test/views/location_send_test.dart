import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// Installs a host allow-check that answers [allow] and records each call.
/// [chatTestWidgets] restores the original page properties afterwards.
List<IsmChatCustomMessageType> _useAllowCheck({required bool allow}) {
  final checked = <IsmChatCustomMessageType>[];
  final current = IsmChatProperties.chatPageProperties;
  IsmChatProperties.chatPageProperties = IsmChatPageProperties(
    header: current.header,
    attachments: current.attachments,
    features: current.features,
    messageStatus: current.messageStatus,
    messageAllowedConfig: MessageAllowedConfig(
      isMessgeAllowed: (_, __, type, ___) async {
        checked.add(type);
        return allow;
      },
    ),
  );
  return checked;
}

Future<List<Placemark>> _office(double latitude, double longitude) async => [
      const Placemark(
        name: 'Office',
        subLocality: 'MG Road',
        subAdministrativeArea: 'Bengaluru',
      ),
    ];

bool _hasLocationMessage(IsmChatPageController page) =>
    page.messages.any((m) => m.customType == IsmChatCustomMessageType.location);

void main() {
  chatTestWidgets('blocked by the host: nothing is sent', (tester, ctx) async {
    ctx.page.conversation = directConversation();
    final checked = _useAllowCheck(allow: false);
    await pumpSdkScreen(tester, child: const SizedBox());

    final sent = await ismChatSendPinnedLocation(
      controller: ctx.page,
      latitude: 12.97,
      longitude: 77.59,
      reverseGeocode: _office,
    );
    await settle(tester);

    expect(sent, isFalse);
    expect(checked, [IsmChatCustomMessageType.location]);
    expect(_hasLocationMessage(ctx.page), isFalse);
    expect(IsmChatUtility.isLoading, isFalse);
  });

  chatTestWidgets('allowed by the host: the location is sent',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    final checked = _useAllowCheck(allow: true);
    await pumpSdkScreen(tester, child: const SizedBox());

    final sent = await ismChatSendPinnedLocation(
      controller: ctx.page,
      latitude: 12.97,
      longitude: 77.59,
      reverseGeocode: _office,
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await settle(tester);

    expect(sent, isTrue);
    expect(checked, [IsmChatCustomMessageType.location]);
    expect(_hasLocationMessage(ctx.page), isTrue);
    expect(IsmChatUtility.isLoading, isFalse);
  }, setUpApi: (api) => api.registerSendDefaults());

  // The chat is not stored locally, so it is created first; that call
  // returns no id. Sending on with an empty conversation id used to show the
  // bubble for a message that could never be saved, queued or sent.
  chatTestWidgets('conversation cannot be created: nothing is shown or sent',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    _useAllowCheck(allow: true);
    await pumpSdkScreen(tester, child: const SizedBox());

    await ismChatSendPinnedLocation(
      controller: ctx.page,
      latitude: 12.97,
      longitude: 77.59,
      reverseGeocode: _office,
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await settle(tester);

    expect(ctx.api.requestsForPath('/chat/conversation', method: 'POST'),
        isNotEmpty);
    expect(_hasLocationMessage(ctx.page), isFalse);
    expect(ctx.api.requestsForPath('/chat/message', method: 'POST'), isEmpty);
    expect(IsmChatUtility.isLoading, isFalse);
  });

  chatTestWidgets('no address: loader closes and nothing is checked or sent',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    final checked = _useAllowCheck(allow: true);
    await pumpSdkScreen(tester, child: const SizedBox());

    final sent = await ismChatSendPinnedLocation(
      controller: ctx.page,
      latitude: 12.97,
      longitude: 77.59,
      reverseGeocode: (_, __) async => const [],
    );
    await settle(tester);

    expect(sent, isFalse);
    expect(checked, isEmpty);
    expect(_hasLocationMessage(ctx.page), isFalse);
    expect(IsmChatUtility.isLoading, isFalse);
  });

  chatTestWidgets('geocoder error: loader closes instead of hanging',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    final checked = _useAllowCheck(allow: true);
    await pumpSdkScreen(tester, child: const SizedBox());

    final sent = await ismChatSendPinnedLocation(
      controller: ctx.page,
      latitude: 12.97,
      longitude: 77.59,
      reverseGeocode: (_, __) async => throw Exception('no network'),
    );
    await settle(tester);

    expect(sent, isFalse);
    expect(checked, isEmpty);
    expect(IsmChatUtility.isLoading, isFalse);
  });
}
