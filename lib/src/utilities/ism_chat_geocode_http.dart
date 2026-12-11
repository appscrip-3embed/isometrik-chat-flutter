import 'dart:convert';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/data/network/chat_api_wrapper.dart';
import 'package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart';

/// Result of a reverse-geocode lookup (no `geocoding` plugin).
typedef IsmChatReverseGeocodeResult = ({String name, String subName});

typedef IsmChatReverseGeocoder = Future<IsmChatReverseGeocodeResult?> Function(
  double latitude,
  double longitude,
);

/// Reverse geocode via Google Geocoding REST API (HTTP only).
Future<IsmChatReverseGeocodeResult?> ismChatReverseGeocodeHttp(
  double latitude,
  double longitude,
) async {
  try {
    final key = IsmChatConfig.communicationConfig.projectConfig.googleApiKey ??
        IsmChatConstants.mapAPIKey;
    final url =
        'https://maps.googleapis.com/maps/api/geocode/json?latlng=$latitude,$longitude&key=$key';
    final response = await IsmChatApiWrapper().get(url, headers: {});
    if (response.hasError) return null;
    final data = jsonDecode(response.data as String) as Map<String, dynamic>;
    final results = data['results'] as List<dynamic>?;
    if (results == null || results.isEmpty) return null;
    final first = results.first as Map<String, dynamic>;
    final formatted = first['formatted_address'] as String? ?? '';
    final components = first['address_components'] as List<dynamic>? ?? [];
    String? locality;
    String? area;
    for (final c in components) {
      final map = c as Map<String, dynamic>;
      final types = (map['types'] as List<dynamic>).cast<String>();
      final long = map['long_name'] as String? ?? '';
      if (types.contains('locality')) locality = long;
      if (types.contains('sublocality') || types.contains('neighborhood')) {
        area ??= long;
      }
    }
    return (
      name: locality ?? formatted.split(',').first.trim(),
      subName: area ?? formatted,
    );
  } catch (e, st) {
    IsmChatSdkEvents.repoError('reverseGeocode', e, st);
    IsmChatLog.error('Reverse geocode $e', st);
    return null;
  }
}