import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:isometrik_chat_flutter/src/utilities/extensions/extensions.dart';
import 'package:path_provider/path_provider.dart';

/// Durable copies of gallery picks for the offline pending queue.
///
/// Gallery / content URIs often vanish after the picker closes (`goBack`) or
/// after an OS temp cleanup. [AttachmentModel.toStorageMap] then drops
/// in-memory `bytes` when `mediaUrl` still points at a file that *looked*
/// readable at save time. Copying into an app-owned folder means reconnect
/// retry can re-read every attachment, not only the first.
///
/// Reuse this for multi-select (`AttachmentMessage:Multiple`), single image /
/// video / GIF pending rows, and any future path that saves media before
/// upload finishes.
class IsmChatPendingMediaStore {
  IsmChatPendingMediaStore._();

  /// Subfolder under the temp directory for pending outbound media.
  static const String folderName = 'ism_pending_media';

  /// Stable name so multi-select indexes do not collide: `{sentAt}_{index}_{safe}`.
  static String durableFileName({
    required int sentAt,
    required int index,
    required String nameWithExtension,
  }) {
    final safeName =
        nameWithExtension.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final trimmed = safeName.trim().isEmpty ? 'media' : safeName.trim();
    return '${sentAt}_${index}_$trimmed';
  }

  /// Writes [bytes] into an app-owned pending-media file.
  ///
  /// Returns the durable absolute path, or `''` when the write fails / on web
  /// (web keeps the byte-string form on the attachment instead).
  ///
  /// Pass [directory] in unit tests to avoid `path_provider`.
  static Future<String> copyToDurablePath({
    required Uint8List bytes,
    required String nameWithExtension,
    required int sentAt,
    int index = 0,
    Directory? directory,
  }) async {
    if (kIsWeb || bytes.isEmpty) {
      return '';
    }
    try {
      final root = directory ?? await _pendingMediaDirectory();
      if (!await root.exists()) {
        await root.create(recursive: true);
      }
      final file = File(
        '${root.path}/${durableFileName(
          sentAt: sentAt,
          index: index,
          nameWithExtension: nameWithExtension,
        )}',
      );
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return '';
    }
  }

  /// Bytes for a pending / deferred upload from whatever the row kept.
  ///
  /// Order: stored [bytes], web byte-string in [source], then a local file at
  /// [source]. Empty when nothing is readable — callers must not send then.
  static Future<Uint8List> bytesFromSource({
    String? source,
    Uint8List? stored,
  }) async {
    if (stored != null && stored.isNotEmpty) {
      return stored;
    }
    final value = source?.trim() ?? '';
    if (value.isEmpty || value == 'null') {
      return Uint8List(0);
    }
    if (value.startsWith('[')) {
      return value.strigToUnit8List;
    }
    if (kIsWeb) {
      return Uint8List(0);
    }
    try {
      final file = File(value);
      if (!await file.exists()) {
        return Uint8List(0);
      }
      return file.readAsBytes();
    } catch (_) {
      return Uint8List(0);
    }
  }

  /// Whether [bytes] are usable for an upload (`ismPostMediaUrl` / presign).
  ///
  /// Deferred image upload used to call the API with `Uint8List(0)` when the
  /// picker dropped in-memory bytes; bail instead so the row stays pending.
  static bool hasUploadableBytes(Uint8List? bytes) =>
      bytes != null && bytes.isNotEmpty;

  static Future<Directory> _pendingMediaDirectory() async {
    final temp = await getTemporaryDirectory();
    return Directory('${temp.path}/$folderName');
  }
}
