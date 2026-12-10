import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/test_bootstrap.dart';

/// Pull-to-refresh and load-more on Flutter's own RefreshIndicator.
void main() {
  setUp(configureChatSdk);
  tearDown(resetChatSdk);

  const rowHeight = 50.0;

  Widget list({required int rows, bool footer = true}) => ListView.builder(
    physics: const AlwaysScrollableScrollPhysics(),
    itemCount: rows + (footer ? 1 : 0),
    itemBuilder: (_, i) => i == rows
        ? const RefreshFooter()
        : SizedBox(height: rowHeight, child: Text('row $i')),
  );

  Future<void> pump(
    WidgetTester tester, {
    required Widget child,
    Future<void> Function()? onRefresh,
    Future<bool> Function()? onLoading,
    Widget? header,
  }) => pumpChatHost(
    tester,
    child: IsmChatPullToRefresh(
      onRefresh: onRefresh,
      onLoading: onLoading,
      header: header,
      child: child,
    ),
  );

  Future<void> pull(WidgetTester tester) async {
    await tester.fling(
      find.byType(Scrollable).first,
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
  }

  Future<void> toEnd(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -5000));
    await tester.pump();
  }

  testWidgets('pulling down refreshes', (tester) async {
    var refreshes = 0;
    await pump(
      tester,
      child: list(rows: 3),
      onRefresh: () async => refreshes++,
    );
    await pull(tester);
    expect(refreshes, 1);
  });

  testWidgets('an empty state can be pulled too', (tester) async {
    var refreshes = 0;
    await pump(
      tester,
      child: const Center(child: Text('nothing here')),
      onRefresh: () async => refreshes++,
    );
    await pull(tester);
    expect(refreshes, 1);
  });

  testWidgets('the end loads the next page once, with the footer spinning', (
    tester,
  ) async {
    var loads = 0;
    final page = Completer<bool>();
    await pump(
      tester,
      child: list(rows: 40),
      onRefresh: () async {},
      onLoading: () {
        loads++;
        return page.future;
      },
    );
    await toEnd(tester);
    expect(loads, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // More scrolling while it loads does not ask again.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pump();
    expect(loads, 1);

    page.complete(false);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
    await toEnd(tester);
    expect(loads, 2);
  });

  testWidgets('no more pages stops loading until a refresh', (tester) async {
    var loads = 0;
    await pump(
      tester,
      child: list(rows: 40),
      onRefresh: () async {},
      onLoading: () async {
        loads++;
        return true;
      },
    );
    await toEnd(tester);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
    await toEnd(tester);
    expect(loads, 1);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
    await tester.pumpAndSettle();
    await pull(tester);
    await toEnd(tester);
    expect(loads, 2);
  });

  testWidgets('a failed page is retried on the next drag only', (tester) async {
    var loads = 0;
    await pump(
      tester,
      child: list(rows: 40),
      onLoading: () async {
        loads++;
        throw Exception('offline');
      },
    );
    await toEnd(tester);
    await tester.pumpAndSettle();
    expect(loads, 1);
    // Still at the end, but nobody dragged: no retry loop.
    await tester.pump(const Duration(seconds: 1));
    expect(loads, 1);

    await toEnd(tester);
    await tester.pumpAndSettle();
    expect(loads, 2);
  });

  testWidgets('a list that fits on screen does not load more', (tester) async {
    var loads = 0;
    await pump(
      tester,
      child: list(rows: 3),
      onLoading: () async {
        loads++;
        return false;
      },
    );
    await toEnd(tester);
    await tester.pumpAndSettle();
    expect(loads, 0);
  });

  testWidgets('a custom header shows while refreshing', (tester) async {
    final done = Completer<void>();
    await pump(
      tester,
      child: list(rows: 3),
      header: const Text('custom header'),
      onRefresh: () => done.future,
    );
    expect(find.text('custom header'), findsNothing);
    await tester.fling(
      find.byType(Scrollable).first,
      const Offset(0, 400),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('custom header'), findsOneWidget);
    // The platform spinner is not shown under it.
    expect(find.byType(RefreshProgressIndicator), findsNothing);

    done.complete();
    await tester.pumpAndSettle();
    expect(find.text('custom header'), findsNothing);
  });
}
