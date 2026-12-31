import 'package:isometrik_chat_flutter/src/res/config/video_compression_config.dart';

class AttachmentConfig {
  AttachmentConfig({
    @Deprecated('No longer used: the attachment grid sizes itself.')
    this.attachmentHight = 130,
    this.attachmentShowperLine = 4,
    this.videoCompression,
    this.showInlineGallery = false,
  });

  /// Ignored. The attachment panel takes the keyboard's height and the bottom
  /// sheet sizes to its tiles.
  @Deprecated('No longer used: the attachment grid sizes itself.')
  int attachmentHight;

  /// Tiles per row in the attachment panel and sheet (default 4).
  int attachmentShowperLine;

  /// Optional platform-specific video compression before upload (mobile only).
  ///
  /// When null, compression stays enabled with [IsmChatVideoCompressionQuality.defaultQuality]
  /// on iOS and Android — same as the legacy SDK behavior.
  final VideoCompressionConfig? videoCompression;

  /// Shows recent photos and videos inside the mobile attachment panel
  /// (WhatsApp style): a strip under the tiles that drags up into a full
  /// gallery with Photos / Albums and multi-select. Tapping a strip item
  /// selects it and opens the gallery. iOS and Android only.
  ///
  /// Off by default because it reads the photo library directly (the Photos
  /// tile uses the system picker, which needs no permission). When on, the
  /// host app must declare:
  ///
  /// * Android: `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`,
  ///   `READ_MEDIA_VISUAL_USER_SELECTED` and `READ_EXTERNAL_STORAGE`
  ///   (`android:maxSdkVersion="32"`). Google Play asks apps holding
  ///   `READ_MEDIA_*` to justify them in the Photo and Video Permissions
  ///   declaration.
  /// * iOS: `NSPhotoLibraryUsageDescription`, and optionally
  ///   `PHPhotoLibraryPreventAutomaticLimitedAccessAlert` = `YES`.
  ///
  /// Without access the panel falls back to the options-only layout.
  final bool showInlineGallery;
}
