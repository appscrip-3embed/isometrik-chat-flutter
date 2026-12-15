import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// The ring on an uploading bubble: follows the upload, cancels it, and
/// steps aside when no upload runs.
void main() {
  Future<void> pump(WidgetTester tester, int sentAt) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: IsmChatUploadIndicator(
            sentAt: sentAt,
            fallback: const Text('preparing'),
          ),
        ),
      ),
    ),
  );

  CircularProgressIndicator ring(WidgetTester tester) =>
      tester.widget(find.byType(CircularProgressIndicator));

  testWidgets('shows progress and cancels on tap', (tester) async {
    const sentAt = 901;
    await pump(tester, sentAt);
    expect(find.text('preparing'), findsOneWidget);

    final upload = IsmChatUploads.begin(sentAt);
    await tester.pump();
    expect(find.text('preparing'), findsNothing);
    // Nothing sent yet: an indeterminate ring.
    expect(ring(tester).value, isNull);

    upload
      ..startPart(1000)
      ..addSent(250);
    await tester.pump();
    expect(ring(tester).value, 0.25);

    await tester.tap(find.byIcon(Icons.close_rounded));
    expect(upload.isCancelled, isTrue);

    IsmChatUploads.end(upload);
    await tester.pump();
    expect(find.text('preparing'), findsOneWidget);
  });

  test('progress spans every file a message expects', () {
    final upload = IsmChatUploads.begin(902)..expect(400);
    addTearDown(() => IsmChatUploads.end(upload));
    upload
      ..startPart(100)
      ..addSent(100);
    expect(upload.progress.value, 0.25);
    upload
      ..startPart(300)
      ..addSent(300);
    expect(upload.progress.value, 1.0);
  });
}
