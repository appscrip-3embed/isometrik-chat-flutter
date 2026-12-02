import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Decode sizes for images shown in chat lists.
///
/// Without one, a photo is decoded at full resolution (a 12 MP camera photo
/// is ~48 MB in memory) to fill a ~250 px bubble. That thrashes the image
/// cache while scrolling media-heavy chats and causes re-decode stutter and
/// iOS memory warnings.
///
/// Only a width is returned, so the image keeps its own aspect ratio;
/// Flutter never upscales a smaller source. Internal to the SDK (not
/// exported).
class IsmChatImageDecodeSize {
  IsmChatImageDecodeSize._();

  /// Decode width (physical px) for an image painted with `BoxFit.cover`
  /// into [frame] (logical px).
  ///
  /// Cover crops the longer side, so a wide image needs more than the frame
  /// width. With [imageAspectRatio] (width / height) known the exact width is
  /// used; otherwise twice the frame's larger side, which keeps images up to
  /// 2:1 sharp. Returns null when [frame] is not a finite, positive size
  /// (decode at full size, as before).
  static int? cover(
    BuildContext context,
    Size? frame, {
    double? imageAspectRatio,
  }) {
    if (frame == null ||
        !frame.width.isFinite ||
        !frame.height.isFinite ||
        frame.width <= 0 ||
        frame.height <= 0) {
      return null;
    }
    final aspect = imageAspectRatio != null && imageAspectRatio > 0
        ? imageAspectRatio
        : null;
    final logicalWidth = aspect == null
        ? math.max(frame.width, frame.height) * 2
        : math.max(frame.width, frame.height * aspect);
    return _physical(context, logicalWidth);
  }

  /// Decode width (physical px) for an image [logicalWidth] wide.
  static int? width(BuildContext context, double logicalWidth) =>
      logicalWidth.isFinite && logicalWidth > 0
          ? _physical(context, logicalWidth)
          : null;

  static int _physical(BuildContext context, double logical) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    return (logical * dpr).ceil();
  }
}
