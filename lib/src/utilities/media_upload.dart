import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// What a media upload sends: bytes already in memory, or a local file read
/// in chunks while it uploads, so a large video is never held whole in memory.
abstract class IsmChatUploadBody {
  const IsmChatUploadBody();

  /// Bytes already in memory (web picks, thumbnails, generated images).
  const factory IsmChatUploadBody.bytes(Uint8List bytes) = _BytesUploadBody;

  /// The file at [path], read while it uploads. Null on web, or when [path]
  /// is not a readable, non-empty file (a URL, a picker URI that is gone).
  static Future<IsmChatUploadBody?> file(String? path) async {
    if (kIsWeb || path == null || path.isEmpty) return null;
    try {
      final file = File(path);
      final length = await file.length();
      return length > 0 ? _FileUploadBody(file, length) : null;
    } on FileSystemException {
      return null;
    }
  }

  /// Total number of bytes sent.
  int get length;

  /// The content in chunks, from the start (each call is a new upload).
  Stream<List<int>> read();
}

class _BytesUploadBody extends IsmChatUploadBody {
  const _BytesUploadBody(this.bytes);

  final Uint8List bytes;

  /// Chunks small enough for steady progress; views, not copies.
  static const int _chunkSize = 64 * 1024;

  @override
  int get length => bytes.length;

  @override
  Stream<List<int>> read() async* {
    for (var start = 0; start < bytes.length; start += _chunkSize) {
      yield Uint8List.sublistView(
        bytes,
        start,
        math.min(start + _chunkSize, bytes.length),
      );
    }
  }
}

class _FileUploadBody extends IsmChatUploadBody {
  const _FileUploadBody(this.file, this.length);

  final File file;

  @override
  final int length;

  @override
  Stream<List<int>> read() => file.openRead();
}

/// One message's media upload: its progress for the bubble, and cancel.
///
/// A message can send several files (an album, a video and its thumbnail);
/// progress covers every byte registered so far. Created and ended by
/// [IsmChatUploads].
class IsmChatUpload {
  IsmChatUpload._(this.sentAt);

  /// The local message (its `sentAt`) this upload belongs to.
  final int sentAt;

  final ValueNotifier<double?> _progress = ValueNotifier<double?>(null);
  final Completer<void> _cancelled = Completer<void>();
  int _expected = 0;
  int _total = 0;
  int _sent = 0;

  /// Share of the bytes sent, 0 to 1. Null until the first byte goes out
  /// (while the upload is being prepared) and on web, where the browser
  /// sends the body in one piece.
  ValueListenable<double?> get progress => _progress;

  /// Whether [cancel] was called.
  bool get isCancelled => _cancelled.isCompleted;

  /// Completes when [cancel] is called; aborts the request in flight.
  Future<void> get whenCancelled => _cancelled.future;

  /// Stops the upload. The message is discarded, not retried later.
  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }

  /// Sets the size of everything this message will upload, when known up
  /// front, so progress does not jump back as each file starts.
  void expect(int bytes) => _expected = math.max(_expected, bytes);

  /// A file of [bytes] starts uploading.
  void startPart(int bytes) => _total += bytes;

  /// [bytes] more were handed to the network.
  void addSent(int bytes) {
    if (kIsWeb) return;
    _sent += bytes;
    final total = math.max(_total, _expected);
    if (total > 0) _progress.value = (_sent / total).clamp(0.0, 1.0);
  }
}

/// Media uploads in progress, by local message `sentAt`.
///
/// Bubbles read [of] to show progress and a cancel button; the send
/// pipeline calls [begin] and always [end] (finished, failed or cancelled),
/// so nothing outlives its upload.
class IsmChatUploads {
  IsmChatUploads._();

  static final Map<int, IsmChatUpload> _active = {};
  static final _UploadChanges _changes = _UploadChanges();

  /// Notifies when an upload begins or ends.
  static Listenable get changes => _changes;

  /// The upload of the message created at [sentAt], if one is running.
  static IsmChatUpload? of(int sentAt) => _active[sentAt];

  /// Starts tracking the upload of the message created at [sentAt]; returns
  /// the running one when it was already started.
  static IsmChatUpload begin(int sentAt) {
    final running = _active[sentAt];
    if (running != null) return running;
    final upload = IsmChatUpload._(sentAt);
    _active[sentAt] = upload;
    _changes.notify();
    return upload;
  }

  /// Stops tracking [upload]; nothing else holds it afterwards.
  static void end(IsmChatUpload upload) {
    if (!identical(_active[upload.sentAt], upload)) return;
    _active.remove(upload.sentAt);
    _changes.notify();
  }

  /// Cancels the upload of the message created at [sentAt], if any.
  static void cancel(int sentAt) => _active[sentAt]?.cancel();
}

class _UploadChanges extends ChangeNotifier {
  void notify() => notifyListeners();
}
