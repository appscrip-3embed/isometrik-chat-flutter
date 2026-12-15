/// Tracks, per conversation, the message time up to which the local history
/// is known to match the server (the "synced-through" watermark).
///
/// Opening a chat fetches only messages newer than a timestamp. That
/// timestamp used to be the newest message stored on the device, but the
/// newest stored message is not always the end of a complete history: a
/// message that arrived live over MQTT after the connection had dropped, or
/// one sent from the offline queue, sits above a hole of messages that never
/// reached the device. Fetching from it skipped the hole for good.
///
/// The watermark only moves when it is safe:
/// - after a server sync of the conversation, to the newest message fetched;
/// - on a live message, only while the connection has stayed up since that
///   conversation's last sync in this run ([connectionLost] ends that).
///
/// Messages sent from this device never move it: their time comes from the
/// device clock, which may be ahead of the server.
///
/// Internal to the SDK (not exported). The persisted copy lives in the user
/// box (see `IsmChatDBWrapper.getSyncedThrough`); this class keeps the
/// in-memory state.
class IsmChatHistorySyncTracker {
  const IsmChatHistorySyncTracker._();

  /// Bumped on every lost connection.
  static int _epoch = 0;

  /// Conversation id → [_epoch] in which its history was last synced.
  static final Map<String, int> _syncedInEpoch = {};

  /// Conversation id → watermark (in-memory copy of the stored value).
  static final Map<String, int> _watermark = {};

  /// Current connection epoch. Read it when a sync request starts and pass
  /// it to [recordSync].
  static int get epoch => _epoch;

  /// The realtime connection dropped: messages may be missed from now on,
  /// so no conversation counts as continuously synced any more.
  static void connectionLost() {
    _epoch++;
    _syncedInEpoch.clear();
  }

  /// In-memory watermark of [conversationId], if known.
  static int? watermarkOf(String conversationId) => _watermark[conversationId];

  /// Seeds the in-memory watermark from storage. A higher value already in
  /// memory wins.
  static void seed(String conversationId, int? watermark) {
    if (conversationId.isEmpty || watermark == null || watermark <= 0) return;
    final current = _watermark[conversationId];
    if (current == null || watermark > current) {
      _watermark[conversationId] = watermark;
    }
  }

  /// A sync of [conversationId] that started in [startedEpoch] succeeded.
  ///
  /// [through]: the newest message time the response proves complete, or
  /// null when it proves nothing new. [contiguous]: whether the history is
  /// now complete from the watermark up to the newest message, so that
  /// later live messages may move it.
  ///
  /// Returns the new watermark to persist, or null when it did not change.
  static int? recordSync(
    String conversationId, {
    required int startedEpoch,
    required int? through,
    required bool contiguous,
  }) {
    if (conversationId.isEmpty) return null;
    final sameConnection = startedEpoch == _epoch;
    if (contiguous && sameConnection) {
      _syncedInEpoch[conversationId] = _epoch;
    }
    return _advance(conversationId, through);
  }

  /// A live message with server time [sentAt] was stored for
  /// [conversationId]. Returns the new watermark to persist, or null when
  /// the message may follow a hole (no sync since the connection dropped)
  /// or did not move it.
  static int? recordLiveMessage(String conversationId, int sentAt) {
    if (conversationId.isEmpty || _syncedInEpoch[conversationId] != _epoch) {
      return null;
    }
    return _advance(conversationId, sentAt);
  }

  /// Forgets everything (logout, local data cleared).
  static void reset() {
    _epoch++;
    _syncedInEpoch.clear();
    _watermark.clear();
  }

  static int? _advance(String conversationId, int? to) {
    if (to == null || to <= 0) return null;
    final current = _watermark[conversationId];
    if (current != null && current >= to) return null;
    _watermark[conversationId] = to;
    return to;
  }
}
