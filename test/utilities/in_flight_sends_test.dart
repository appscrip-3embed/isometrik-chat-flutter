import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/src/utilities/in_flight_sends.dart';

void main() {
  test('a held message cannot be claimed until it is released', () {
    final release = IsmChatInFlightSends.hold('c', 1);
    expect(IsmChatInFlightSends.tryClaim('c', 1), isFalse);
    release();
    expect(IsmChatInFlightSends.tryClaim('c', 1), isTrue);
    IsmChatInFlightSends.releaseClaim('c', 1);
  });

  test('two flushes cannot claim the same row', () {
    expect(IsmChatInFlightSends.tryClaim('c', 2), isTrue);
    expect(IsmChatInFlightSends.tryClaim('c', 2), isFalse);
    IsmChatInFlightSends.releaseClaim('c', 2);
    expect(IsmChatInFlightSends.tryClaim('c', 2), isTrue);
    IsmChatInFlightSends.releaseClaim('c', 2);
  });

  test('other chats and other messages are not blocked', () {
    final release = IsmChatInFlightSends.hold('c', 3);
    expect(IsmChatInFlightSends.tryClaim('d', 3), isTrue);
    expect(IsmChatInFlightSends.tryClaim('c', 4), isTrue);
    IsmChatInFlightSends.releaseClaim('d', 3);
    IsmChatInFlightSends.releaseClaim('c', 4);
    release();
  });

  test('overlapping holds: only the last release frees the message', () {
    final send = IsmChatInFlightSends.hold('c', 5);
    final discard = IsmChatInFlightSends.hold('c', 5);
    send();
    send(); // Releasing twice must not end the other hold.
    expect(IsmChatInFlightSends.tryClaim('c', 5), isFalse);
    discard();
    expect(IsmChatInFlightSends.tryClaim('c', 5), isTrue);
    IsmChatInFlightSends.releaseClaim('c', 5);
  });

  test('a skipped flush is run once, after the last release', () {
    var runs = 0;
    final release = IsmChatInFlightSends.hold('c', 6);
    IsmChatInFlightSends.tryClaim('c', 6, onReleased: () => runs++);
    IsmChatInFlightSends.tryClaim('c', 6, onReleased: () => runs++);
    expect(runs, 0);
    release();
    expect(runs, 1);
    IsmChatInFlightSends.hold('c', 6)();
    expect(runs, 1);
  });
}
