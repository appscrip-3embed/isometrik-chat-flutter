import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/test_bootstrap.dart';
import '../helpers/ui_test_helpers.dart';

/// WhatsApp-style selection on the real chat page: Forward / Delete from the
/// long-press menu swap the composer for the action pill and add a checkbox
/// column to every row (inside the unbounded-height message list).
void main() {
  for (final action in [
    IsmChatFocusMenuType.forward,
    IsmChatFocusMenuType.delete,
  ]) {
    chatTestWidgets('${action.name} lays out selection mode without errors',
        (tester, ctx) async {
      await mountChatPageForUi(tester, ctx, messageBody: 'pick me');
      final context = IsmChatConfig.kNavigatorKey.currentContext!;

      await ctx.page.onMenuItemSelected(
        action,
        ctx.page.messages.firstWhere((m) => m.body == 'pick me'),
        context,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      expect(find.byType(IsmChatMessageSelectionBar), findsOneWidget);
      expect(find.byType(IsmChatMessageField), findsNothing);
      expect(find.text(IsmChatStrings.nSelected(1)), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);

      ctx.page.exitMessageSelection();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.byType(IsmChatMessageSelectionBar), findsNothing);
      expect(find.byIcon(Icons.check_rounded), findsNothing);
    }, setUpApi: (api) => api.registerSendDefaults());
  }
}
