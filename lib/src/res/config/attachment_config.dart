import 'package:isometrik_chat_flutter/src/res/config/video_compression_config.dart';

class AttachmentConfig {
  AttachmentConfig({
    @Deprecated('No longer used: the attachment grid sizes itself.')
    this.attachmentHight = 130,
    this.attachmentShowperLine = 4,
    this.videoCompression,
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
}
