import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

void main() {
  const conversationId = 'conv-vector-1';

  // Produced by the previous implementation (package:encrypt 5.0.3). The
  // cipher now calls pointycastle directly; these must keep decrypting, or
  // messages already sent or stored would show as ciphertext.
  const legacyText =
      'k580AOX8DQz+Swa1:FcSLXuRaSPIVinpADxphbkvlYCSbjaLOajqSN2x5jIQoUv4h+kkm2K/VoQ==';
  const legacyEmpty = 'uEWRwDLQvKXHg3VU:crJwuW9DfjWwNKux031JyQ==';

  setUp(IsmChatUtility.clearDecryptedBodiesCache);

  test('decrypts messages encrypted by the previous library', () {
    expect(
      IsmChatUtility.decryptMessage(legacyText, conversationId),
      'Hello, 世界 👋 at 10:30',
    );
    expect(IsmChatUtility.decryptMessage(legacyEmpty, conversationId), '');
  });

  test('round-trips, with a fresh nonce for every message', () {
    final first = IsmChatUtility.encryptMessage('Hello', conversationId);
    final second = IsmChatUtility.encryptMessage('Hello', conversationId);
    expect(first, isNot(second));
    expect(first.split(':').first, isNot(second.split(':').first));
    expect(IsmChatUtility.decryptMessage(first, conversationId), 'Hello');
    expect(IsmChatUtility.decryptMessage(second, conversationId), 'Hello');
  });

  test('anything that does not verify is returned unchanged', () {
    // Wrong conversation key: the GCM tag check fails.
    expect(IsmChatUtility.decryptMessage(legacyText, 'other'), legacyText);
    // Plain text that happens to contain one colon.
    expect(
      IsmChatUtility.decryptMessage('Meet at 10:30', conversationId),
      'Meet at 10:30',
    );
    // Tampered ciphertext.
    final tampered = legacyText.replaceRange(
      legacyText.length - 6,
      legacyText.length - 5,
      legacyText[legacyText.length - 6] == 'A' ? 'B' : 'A',
    );
    expect(IsmChatUtility.decryptMessage(tampered, conversationId), tampered);
  });

  test('an empty conversation id leaves the text as is', () {
    expect(IsmChatUtility.encryptMessage('Hello', ''), 'Hello');
    expect(IsmChatUtility.decryptMessage('a:b', ''), 'a:b');
  });
}
