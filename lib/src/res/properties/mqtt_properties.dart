import 'package:flutter/foundation.dart';

class IsmMqttProperties {
  IsmMqttProperties({
    this.autoReconnect = true,
    // mqtt_client logs with print(), which also runs in release builds and
    // includes the broker credentials. Pass `true` to log in release.
    this.enableLogging = kDebugMode,
    this.shouldSetupMqtt = true,
    this.awaitSetup = true,
    this.topics,
    this.topicChannels,
  });

  final bool autoReconnect;
  final bool enableLogging;
  final bool shouldSetupMqtt;

  /// When `true` (default), `IsmChat.i.initialize` waits for the MQTT broker
  /// connect and its initial REST sync before returning.
  ///
  /// When `false`, `initialize` returns as soon as the config and local
  /// database are ready, so the host can mount the chat UI and render cached
  /// conversations immediately. MQTT setup then runs in the background; its
  /// state is reported through `mqttConnectionStatus`.
  final bool awaitSetup;
  final List<String>? topics;
  final List<String>? topicChannels;
}
