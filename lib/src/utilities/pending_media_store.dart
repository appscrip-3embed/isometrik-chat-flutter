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
    Directory? directory,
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
      final file = File(
        await resolveLocalPath(value, directory: directory) ?? value,
      );
      if (!await file.exists()) {
        return Uint8List(0);
      }
      return file.readAsBytes();
    } catch (_) {
      return Uint8List(0);
    }
  }

  /// Where the file saved at [source] is now.
  ///
  /// Rows keep the absolute path of their durable copy, and on iOS that path
  /// changes when the app is updated or reinstalled: the app's data folder
  /// moves, with its files. A path that is gone but points into the
  /// pending-media folder is looked up by name in the folder's current
  /// location. Otherwise [source] comes back unchanged.
  ///
  /// Pass [directory] in unit tests to avoid `path_provider`.
  static Future<String?> resolveLocalPath(
    String? source, {
    Directory? directory,
  }) async {
    final value = source?.trim() ?? '';
    if (kIsWeb || value.isEmpty || value.startsWith('[')) {
      return source;
    }
    try {
      if (await File(value).exists()) {
        return value;
      }
      const marker = '/$folderName/';
      final at = value.lastIndexOf(marker);
      if (at < 0) {
        return source;
      }
      final name = value.substring(at + marker.length);
      if (name.isEmpty || name.contains('/')) {
        return source;
      }
      final root = directory ?? await _pendingMediaDirectory();
      final moved = '${root.path}/$name';
      return await File(moved).exists() ? moved : source;
    } catch (_) {
      return source;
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
