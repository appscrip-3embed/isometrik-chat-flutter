import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

void main() {
  Future<void> pump(WidgetTester tester, VoidCallback? onSwipeRight) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: IsmChatSwipeBackDetector(
            onSwipeRight: onSwipeRight,
            // Hit-testable like a real page (a Scaffold); an empty SizedBox
            // receives no pointer events.
            child: const ColoredBox(
              key: Key('page'),
              color: Color(0xFFFFFFFF),
              child: SizedBox.expand(),
            ),
          ),
        ),
      );

  testWidgets('fires only for a deliberate rightward swipe', (tester) async {
    var swipes = 0;
    await pump(tester, () => swipes++);
    final page = find.byKey(const Key('page'));

    await tester.fling(page, const Offset(250, 0), 1200);
    await tester.pumpAndSettle();
    expect(swipes, 1);

    // Leftward, too short, or too slow: ignored.
    await tester.fling(page, const Offset(-250, 0), 1200);
    await tester.fling(page, const Offset(60, 0), 1200);
    await tester.timedDrag(
      page,
      const Offset(250, 0),
      const Duration(seconds: 2),
    );
    await tester.pumpAndSettle();
    expect(swipes, 1);
  });

  testWidgets('without a callback it adds no gesture handling',
      (tester) async {
    await pump(tester, null);
    expect(find.byType(GestureDetector), findsNothing);
  });
}
