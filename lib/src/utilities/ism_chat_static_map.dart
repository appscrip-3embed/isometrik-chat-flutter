import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Builds a Google Static Maps image URL for inline location previews.
///
/// Uses HTTP only (no `google_maps_flutter` / Core Location in the host binary).
String ismChatStaticMapImageUrl({
  required double latitude,
  required double longitude,
  int width = 600,
  int height = 300,
  int zoom = 16,
}) {
  final key = IsmChatConfig.communicationConfig.projectConfig.googleApiKey ??
      IsmChatConstants.mapAPIKey;
  final center = '$latitude,$longitude';
  return 'https://maps.googleapis.com/maps/api/staticmap'
      '?center=$center'
      '&zoom=$zoom'
      '&size=${width}x$height'
      '&markers=color:red%7C$center'
      '&key=$key';
}