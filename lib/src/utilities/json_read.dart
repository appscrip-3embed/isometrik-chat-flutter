/// Tolerant readers for server / MQTT JSON fields.
///
/// Payloads come from several platforms and SDK versions: a number can
/// arrive as `int`, `double` or `String`, a map as an encoded string, an id
/// as a number. A strict `as int` / `as String` cast threw and dropped the
/// whole message (or event). These return the same defaults the models used
/// for a missing field. Internal to the SDK (not exported).
library;

import 'dart:convert';

int? ismReadInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    return int.tryParse(value) ?? double.tryParse(value)?.toInt();
  }
  return null;
}

double? ismReadDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

String? ismReadString(Object? value) {
  if (value == null) return null;
  if (value is String) return value;
  if (value is num || value is bool) return value.toString();
  return null;
}

/// A JSON object as `Map<String, dynamic>`, also when it was sent encoded
/// as a string. Null for anything else.
Map<String, dynamic>? ismReadMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  if (value is String && value.trim().startsWith('{')) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
  }
  return null;
}
