import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

const _primary = Color.fromARGB(255, 35, 71, 188);

/// Real SDK avatar (no image → initials) instead of the UI-test stub.
void _useDefaultHeaderAvatar() {
  final saved = IsmChatProperties.chatPageProperties;
  IsmChatProperties.chatPageProperties = IsmChatPageProperties(
    header: IsmChatPageHeaderProperties(
      profileImageUrl: (_, __, ___) => '',
    ),
    attachments: saved.attachments,
    features: saved.features,
    messageStatus: saved.messageStatus,
  );
}

void _useTheme(IsmChatHeaderTheme headerTheme) {
  IsmChatConfig.chatLightTheme = IsmChatThemeData(
    primaryColor: _primary,
    chatPageHeaderTheme: headerTheme,
  );
  addTearDown(() => IsmChatConfig.chatLightTheme = IsmChatThemeData.light());
}

({Color initials, Color fill}) _avatarColors(WidgetTester tester) {
  final avatar = find.byType(IsmChatImage);
  final text = tester.widget<Text>(
    find.descendant(of: avatar, matching: find.byType(Text)),
  );
  final circle = tester
      .widgetList<Container>(
        find.descendant(of: avatar, matching: find.byType(Container)),
      )
      .map((c) => c.decoration)
      .whereType<BoxDecoration>()
      .firstWhere((d) => d.shape == BoxShape.circle);
  return (initials: text.style!.color!, fill: circle.color!);
}

Future<void> _pumpHeader(WidgetTester tester, ChatTestContext ctx) async {
  seedChatPageForUi(ctx.page);
  _useDefaultHeaderAvatar();
  await pumpSdkScreen(
    tester,
    child: Scaffold(appBar: IsmChatPageHeader()),
  );
}

void main() {
  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  chatTestWidgets(
    'initials stay visible when the header uses the primary color',
    (tester, ctx) async {
      // Header theme without backgroundColor → header paints primaryColor
      // (SDK example setup). Initials used to be primary-on-primary.
      _useTheme(IsmChatHeaderTheme());
      await _pumpHeader(tester, ctx);

      final colors = _avatarColors(tester);
      final opaqueFill = Color.alphaBlend(colors.fill, _primary);
      expect(
        IsmChatDesignTokens.contrastRatio(colors.initials, opaqueFill),
        greaterThanOrEqualTo(3),
      );
    },
    setUpApi: (api) => api.registerSendDefaults(),
  );

  chatTestWidgets(
    'keeps primary-colored initials when the header already contrasts',
    (tester, ctx) async {
      _useTheme(IsmChatHeaderTheme(backgroundColor: Colors.white));
      await _pumpHeader(tester, ctx);

      expect(_avatarColors(tester).initials, _primary);
    },
    setUpApi: (api) => api.registerSendDefaults(),
  );
}
