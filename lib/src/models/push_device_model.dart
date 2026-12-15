import 'dart:convert';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/json_read.dart';

/// One device registered for push notifications, as returned by
/// `GET /chat/push/device-tokens`.
///
/// [token] is masked by the server: it identifies the device in a list, it
/// cannot be used to send a push.
///
/// Parsing is tolerant: field names that differ between backend versions
/// are read from their known aliases, and the full server object stays in
/// [raw].
class IsmChatPushDeviceModel {
  const IsmChatPushDeviceModel({
    required this.deviceId,
    this.platform,
    this.token,
    this.appVersion,
    this.sdkVersion,
    this.createdAt,
    this.updatedAt,
    this.raw = const {},
  });

  factory IsmChatPushDeviceModel.fromMap(Map<String, dynamic> map) =>
      IsmChatPushDeviceModel(
        deviceId: ismReadString(map['deviceId']) ?? '',
        platform: ismReadString(map['platform']),
        token: ismReadString(map['token'] ?? map['maskedToken']),
        appVersion: ismReadString(map['appVersion']),
        sdkVersion: ismReadString(map['sdkVersion']),
        createdAt: _readDate(map['createdAt']),
        updatedAt: _readDate(map['updatedAt'] ?? map['lastUpdatedAt']),
        raw: map,
      );

  /// Reads the device list from a response body: a bare list, or a list
  /// under `data`, `deviceTokens`, `devices` or `tokens` (also one level
  /// inside `data`). Entries that are not objects are skipped.
  static List<IsmChatPushDeviceModel> listFromResponse(Object? body) {
    var decoded = body;
    if (decoded is String) {
      try {
        decoded = jsonDecode(decoded);
      } catch (_) {
        return const [];
      }
    }
    final list = _findList(decoded) ?? _findList(_mapOf(decoded)?['data']);
    if (list == null) return const [];
    return [
      for (final item in list)
        if (ismReadMap(item) case final map?)
          IsmChatPushDeviceModel.fromMap(map),
    ];
  }

  static const _listKeys = ['data', 'deviceTokens', 'devices', 'tokens'];

  static List<dynamic>? _findList(Object? value) {
    if (value is List) return value;
    final map = _mapOf(value);
    if (map == null) return null;
    for (final key in _listKeys) {
      final candidate = map[key];
      if (candidate is List) return candidate;
    }
    return null;
  }

  static Map<String, dynamic>? _mapOf(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : null;

  /// Accepts epoch milliseconds, epoch seconds or an ISO-8601 string.
  static DateTime? _readDate(Object? value) {
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    final number = ismReadInt(value);
    if (number == null || number <= 0) return null;
    // Below 1e12 is seconds (1e12 ms is in 2001).
    return DateTime.fromMillisecondsSinceEpoch(
      number < 1000000000000 ? number * 1000 : number,
    );
  }

  /// The id the host app passed as `IsmChatProjectConfig.deviceId`.
  final String deviceId;

  /// `android`, `ios` or `web`.
  final String? platform;

  /// The masked push token.
  final String? token;

  final String? appVersion;
  final String? sdkVersion;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// The server object as received.
  final Map<String, dynamic> raw;

  /// Whether this entry is the device the SDK is running on.
  bool get isCurrentDevice =>
      deviceId.isNotEmpty &&
      deviceId == IsmChatConfig.communicationConfig.projectConfig.deviceId;

  @override
  String toString() =>
      'IsmChatPushDeviceModel(deviceId: $deviceId, platform: $platform, token: $token, appVersion: $appVersion, sdkVersion: $sdkVersion, createdAt: $createdAt, updatedAt: $updatedAt)';
}
