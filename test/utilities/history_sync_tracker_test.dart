import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/src/utilities/history_sync_tracker.dart';

void main() {
  const chat = 'conv-1';

  setUp(IsmChatHistorySyncTracker.reset);

  test('live message before any sync does not move the mark', () {
    expect(IsmChatHistorySyncTracker.recordLiveMessage(chat, 5000), isNull);
    expect(IsmChatHistorySyncTracker.watermarkOf(chat), isNull);
  });

  test('complete sync sets the mark; live messages then move it', () {
    final epoch = IsmChatHistorySyncTracker.epoch;
    expect(
      IsmChatHistorySyncTracker.recordSync(
        chat,
        startedEpoch: epoch,
        through: 1000,
        contiguous: true,
      ),
      1000,
    );
    expect(IsmChatHistorySyncTracker.recordLiveMessage(chat, 2000), 2000);
    expect(IsmChatHistorySyncTracker.watermarkOf(chat), 2000);
    // Older or equal live messages do not move it back.
    expect(IsmChatHistorySyncTracker.recordLiveMessage(chat, 1500), isNull);
    expect(IsmChatHistorySyncTracker.watermarkOf(chat), 2000);
  });

  test('a dropped connection stops live messages moving the mark', () {
    IsmChatHistorySyncTracker.recordSync(
      chat,
      startedEpoch: IsmChatHistorySyncTracker.epoch,
      through: 1000,
      contiguous: true,
    );
    IsmChatHistorySyncTracker.connectionLost();
    expect(IsmChatHistorySyncTracker.recordLiveMessage(chat, 5000), isNull);
    expect(IsmChatHistorySyncTracker.watermarkOf(chat), 1000);
  });

  test('a sync that spanned a drop moves the mark but not contiguity', () {
    final started = IsmChatHistorySyncTracker.epoch;
    IsmChatHistorySyncTracker.connectionLost();
    expect(
      IsmChatHistorySyncTracker.recordSync(
        chat,
        startedEpoch: started,
        through: 3000,
        contiguous: true,
      ),
      3000,
    );
    expect(IsmChatHistorySyncTracker.recordLiveMessage(chat, 4000), isNull);
  });

  test('a non-contiguous sync keeps live messages from moving the mark', () {
    IsmChatHistorySyncTracker.recordSync(
      chat,
      startedEpoch: IsmChatHistorySyncTracker.epoch,
      through: null,
      contiguous: false,
    );
    expect(IsmChatHistorySyncTracker.recordLiveMessage(chat, 4000), isNull);
  });

  test('seed keeps the higher of stored and in-memory marks', () {
    IsmChatHistorySyncTracker.seed(chat, 1000);
    expect(IsmChatHistorySyncTracker.watermarkOf(chat), 1000);
    IsmChatHistorySyncTracker.seed(chat, 500);
    expect(IsmChatHistorySyncTracker.watermarkOf(chat), 1000);
    IsmChatHistorySyncTracker.seed(chat, null);
    expect(IsmChatHistorySyncTracker.watermarkOf(chat), 1000);
  });

  test('reset forgets marks and contiguity', () {
    IsmChatHistorySyncTracker.recordSync(
      chat,
      startedEpoch: IsmChatHistorySyncTracker.epoch,
      through: 1000,
      contiguous: true,
    );
    IsmChatHistorySyncTracker.reset();
    expect(IsmChatHistorySyncTracker.watermarkOf(chat), isNull);
    expect(IsmChatHistorySyncTracker.recordLiveMessage(chat, 2000), isNull);
  });
}
