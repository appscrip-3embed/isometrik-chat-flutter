import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/src/utilities/row_change_tracker.dart';

void main() {
  test('a row is newer while it is being saved', () {
    final tracker = IsmChatRowChangeTracker()..begin('a');
    expect(tracker.isNewer('a', tracker.revision), isTrue);
    expect(tracker.isNewer('b', tracker.revision), isFalse);
  });

  test('a save is newer than earlier snapshots only', () {
    final tracker = IsmChatRowChangeTracker()..begin('a');
    final before = tracker.revision;
    expect(tracker.end('a', saved: true), isTrue);
    expect(tracker.isNewer('a', before), isTrue);
    expect(tracker.isNewer('a', tracker.revision), isFalse);
  });

  test('a save that wrote nothing is not newer', () {
    final tracker = IsmChatRowChangeTracker()..begin('a');
    final before = tracker.revision;
    tracker.end('a', saved: false);
    expect(tracker.isNewer('a', before), isFalse);
  });

  test('only the last overlapping save is the latest', () {
    final tracker = IsmChatRowChangeTracker()
      ..begin('a')
      ..begin('a');
    expect(tracker.end('a', saved: true), isFalse);
    expect(tracker.isNewer('a', tracker.revision), isTrue);
    expect(tracker.end('a', saved: true), isTrue);
  });

  test('forgetUpTo keeps changes made after that revision', () {
    final tracker = IsmChatRowChangeTracker()
      ..begin('old')
      ..end('old', saved: true);
    final revision = tracker.revision;
    tracker
      ..begin('new')
      ..end('new', saved: true)
      ..forgetUpTo(revision);
    expect(tracker.isNewer('old', 0), isFalse);
    expect(tracker.isNewer('new', revision), isTrue);
  });
}
