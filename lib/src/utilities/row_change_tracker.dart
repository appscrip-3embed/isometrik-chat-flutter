/// Knows which chat-list rows on screen are newer than a database snapshot.
///
/// A full list reload reads the database and can then spend seconds decoding
/// it. A row that changed in that time must not be replaced by the older copy.
class IsmChatRowChangeTracker {
  int _revision = 0;
  final Map<String, int> _savedAt = {};
  final Map<String, int> _saving = {};

  /// Read this before reading the database, then pass it to [isNewer].
  int get revision => _revision;

  /// A save of row [id] is about to start.
  void begin(String id) => _saving[id] = (_saving[id] ?? 0) + 1;

  /// A save started with [begin] finished; [saved] is whether it wrote.
  ///
  /// Returns whether it was the last one running for [id]. While another is
  /// still running, the row on screen already shows that newer change.
  bool end(String id, {required bool saved}) {
    final left = (_saving[id] ?? 1) - 1;
    if (left > 0) {
      _saving[id] = left;
    } else {
      _saving.remove(id);
    }
    if (saved) _savedAt[id] = ++_revision;
    return left <= 0;
  }

  /// Whether row [id] changed after a snapshot taken at [revision].
  bool isNewer(String id, int revision) =>
      _saving.containsKey(id) || (_savedAt[id] ?? 0) > revision;

  /// Drops records that a reload started at or after [revision] cannot need.
  void forgetUpTo(int revision) =>
      _savedAt.removeWhere((_, savedAt) => savedAt <= revision);
}
