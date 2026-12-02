import 'dart:collection';
import 'package:flutter/foundation.dart';

/// Aspect ratios (width / height) measured for chat media that arrived
/// without `mediaWidth` / `mediaHeight`.
///
/// A bubble measures its media asynchronously, and the result used to live
/// only in the widget's `State`. Every fresh copy of the bubble started
/// without it: on long-press, the focus-menu Hero flight and the menu's own
/// copy, and a row scrolled back into view (rows are not kept alive). Those
/// copies laid out with the default frame and a different decode width,
/// which missed the image cache, showed the loading placeholder, then resized.
/// That showed up as a flicker. With the measured ratio here, a new copy
/// starts at the final size and hits the image cache in its first frame.
///
/// Internal to the SDK (not exported).
class IsmChatMediaAspectRatioCache {
  IsmChatMediaAspectRatioCache._();

  /// Upper bound on string-keyed entries (a double plus a URL each).
  static const int maxEntries = 512;

  /// Longer sources are inline data (e.g. a base64 thumbnail), not a URL or
  /// path; holding them as keys would keep that data alive, so they are
  /// skipped.
  static const int maxSourceLength = 2048;

  static bool _usable(String source) =>
      source.isNotEmpty && source.length <= maxSourceLength;

  static final LinkedHashMap<String, double> _bySource =
      LinkedHashMap<String, double>();

  /// Bytes are keyed by identity and released with them.
  static final Expando<double> _byBytes = Expando<double>('aspectRatio');

  /// Ratio for [bytes] (by identity) or [source] (URL or local path).
  static double? lookup({Uint8List? bytes, String? source}) {
    if (bytes != null && bytes.isNotEmpty) {
      final ratio = _byBytes[bytes];
      if (ratio != null) return ratio;
    }
    if (source == null || !_usable(source)) return null;
    final ratio = _bySource.remove(source);
    if (ratio != null) _bySource[source] = ratio; // most recently used
    return ratio;
  }

  /// Remembers [ratio] for [bytes] and/or [source]; ignores invalid ratios.
  static void store(double ratio, {Uint8List? bytes, String? source}) {
    if (!ratio.isFinite || ratio <= 0) return;
    if (bytes != null && bytes.isNotEmpty) _byBytes[bytes] = ratio;
    if (source == null || !_usable(source)) return;
    _bySource
      ..remove(source)
      ..[source] = ratio;
    while (_bySource.length > maxEntries) {
      _bySource.remove(_bySource.keys.first);
    }
  }

  @visibleForTesting
  static void clear() => _bySource.clear();
}
