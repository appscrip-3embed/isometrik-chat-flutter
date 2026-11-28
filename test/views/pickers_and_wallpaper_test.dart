import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

void main() {
  chatTestWidgets('picker row shows a tick only when selected',
      (tester, ctx) async {
    var taps = 0;
    await pumpSdkScreen(
      tester,
      child: Scaffold(
        body: Column(
          children: [
            IsmChatPickerRow(
              avatar: const SizedBox(),
              title: const Text('Selected person'),
              subtitle: 'sel@test.com',
              selected: true,
              onTap: () => taps++,
            ),
            IsmChatPickerRow(
              avatar: const SizedBox(),
              title: const Text('Other person'),
              selected: false,
              onTap: () {},
            ),
          ],
        ),
      ),
    );

    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.tap(find.text('Selected person'));
    expect(taps, 1);
  });

  chatTestWidgets('picker chip removes on tap', (tester, ctx) async {
    var removed = false;
    await pumpSdkScreen(
      tester,
      child: Scaffold(
        body: IsmChatPickerSelectionBar(
          chips: [
            IsmChatPickerChip(
              avatar: const SizedBox(),
              label: 'Ritik',
              onRemove: () => removed = true,
            ),
          ],
          action: IsmChatPickerConfirmButton(
            icon: Icons.check_rounded,
            onPressed: () {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('Ritik'));
    expect(removed, isTrue);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  chatTestWidgets('add participants uses localized title and search',
      (tester, ctx) async {
    ctx.page.conversation = groupConversation();
    await pumpSdkScreen(tester, child: const IsmChatGroupEligibleUser());

    expect(find.text(IsmChatStrings.addParticioants), findsOneWidget);
    expect(find.byType(IsmChatUserListSearchBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('contact picker uses the localized title',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    await pumpSdkScreen(tester, child: const IsmChatContactView());

    expect(find.text(IsmChatStrings.contactsToSend), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('wallpaper preview shows sample bubbles and set button',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    await pumpSdkScreen(
      tester,
      child: const IsmChatWallpaperPreview(
        backgroundColor: '#FFE0F2F1',
        imagePath: null,
        assetSrNo: 3,
      ),
    );

    expect(find.text(IsmChatStrings.preview), findsOneWidget);
    expect(find.text(IsmChatStrings.wallpaperSampleIncoming), findsOneWidget);
    expect(find.text(IsmChatStrings.wallpaperSampleOutgoing), findsOneWidget);
    expect(find.text(IsmChatStrings.setWallpaper), findsOneWidget);
    expect(find.text('Hiiiiii'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  chatTestWidgets('wallpaper sheet shows segmented photo / colour tabs',
      (tester, ctx) async {
    ctx.page.conversation = directConversation();
    await pumpSdkScreen(
      tester,
      child: const Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ImsChatShowWallpaper(),
        ),
      ),
    );

    expect(find.text(IsmChatStrings.wallpaper), findsOneWidget);
    expect(find.byType(IsmChatSegmentedTabs), findsOneWidget);
    expect(find.text(IsmChatStrings.photos), findsOneWidget);
    expect(find.text(IsmChatStrings.colors), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
