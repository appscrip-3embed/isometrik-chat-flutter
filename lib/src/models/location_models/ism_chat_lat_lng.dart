import 'dart:math';

/// Latitude/longitude pair used by the chat SDK without linking map plugins.
///
/// Replaces `google_maps_flutter` [LatLng] in the core package so hosts that
/// omit the optional location add-on are not required to ship Core Location
/// usage strings in Info.plist.
class IsmChatLatLng {
  const IsmChatLatLng(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  /// Great-circle distance to [other] in kilometers (Haversine).
  double distanceInKmTo(IsmChatLatLng other) {
    var lat1 = latitude, lon1 = longitude, lat2 = other.latitude,
        lon2 = other.longitude;
    const p = 0.017453292519943295;
    final c = cos;
    final a = 0.5 -
        c((lat2 - lat1) * p) / 2 +
        c(lat1 * p) * c(lat2 * p) * (1 - c((lon2 - lon1) * p)) / 2;
    return 12742 * asin(sqrt(a));
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IsmChatLatLng &&
          latitude == other.latitude &&
          longitude == other.longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);
}