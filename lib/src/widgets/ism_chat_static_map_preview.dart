import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/ism_chat_static_map.dart';

/// Non-interactive map thumbnail for shared location messages (static map API).
class IsmChatStaticMapPreview extends StatelessWidget {
  const IsmChatStaticMapPreview({
    super.key,
    required this.position,
    this.height,
    this.width,
    this.zoom = 16,
  });

  final IsmChatLatLng position;
  final double? height;
  final double? width;
  final int zoom;

  @override
  Widget build(BuildContext context) {
    final logicalWidth = width ?? MediaQuery.sizeOf(context).width;
    final logicalHeight = height ?? 160.0;
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0).round();
    final url = ismChatStaticMapImageUrl(
      latitude: position.latitude,
      longitude: position.longitude,
      width: (logicalWidth * dpr).round().clamp(100, 640),
      height: (logicalHeight * dpr).round().clamp(80, 640),
      zoom: zoom,
    );
    return SizedBox(
      height: logicalHeight,
      width: width,
      child: CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        placeholder: (_, __) => ColoredBox(
          color: IsmChatColors.greyColor.withValues(alpha: .2),
          child: const Center(child: Icon(Icons.map_outlined)),
        ),
        errorWidget: (_, __, ___) => ColoredBox(
          color: IsmChatColors.greyColor.withValues(alpha: .2),
          child: const Center(child: Icon(Icons.location_on_outlined)),
        ),
      ),
    );
  }
}