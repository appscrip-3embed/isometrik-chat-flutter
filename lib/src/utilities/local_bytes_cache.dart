import 'dart:collection';
import 'dart:typed_data';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Decoded bytes for local media stored as a `"[1, 2, 3]"` string (web
/// files, video thumbnails before upload), shared across rebuilds.
///
/// Widgets used to `jsonDecode` that string on every build. Besides the
/// decode cost, each build produced a new `Uint8List`; `MemoryImage`
/// compares bytes by identity, so the image cache missed and the picture was
/// decoded (and flickered) again on every rebuild.
///
/// Bounded LRU. The key is built from the string's length, hash and both
/// ends, so the (large) source strings themselves are not retained.
/// Internal to the SDK (not exported).
class IsmChatLocalBytesCache {
  IsmChatLocalBytesCache._();

  static const int _maxEntries = 40;
  static const int _maxTotalBytes = 24 * 1024 * 1024;

  static final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  static int _totalBytes = 0;

  /// Bytes for [source]; the same instance for the same content while cached.
  static Uint8List decode(String source) {
    if (source.isEmpty || source == 'null') return Uint8List(0);
    final key = _keyFor(source);
    final hit = _entries.remove(key);
    if (hit != null) {
      _entries[key] = hit; // most recently used
      return hit;
    }
    final bytes = source.strigToUnit8List;
    if (bytes.isEmpty || bytes.length > _maxTotalBytes) return bytes;
    _entries[key] = bytes;
    _totalBytes += bytes.length;
    while (_entries.length > _maxEntries || _totalBytes > _maxTotalBytes) {
      final oldest = _entries.keys.first;
      _totalBytes -= _entries.remove(oldest)?.length ?? 0;
    }
    return bytes;
  }

  static String _keyFor(String source) {
    const edge = 48;
    final head = source.length <= edge ? source : source.substring(0, edge);
    final tail =
        source.length <= edge * 2 ? '' : source.substring(source.length - edge);
    return '${source.length}:${source.hashCode}:$head:$tail';
  }

  /// Drops every cached entry (e.g. on logout).
  static void clear() {
    _entries.clear();
    _totalBytes = 0;
  }
}
