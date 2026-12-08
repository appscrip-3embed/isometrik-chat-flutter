import 'package:mqtt_client/mqtt_client.dart';

class IsmChatMqttConfig {
  const IsmChatMqttConfig({
    required this.hostName,
    required this.port,
    this.useWebSocket = false,
    this.websocketProtocols = MqttClientConstants.protocolsSingleDefault,
    this.secure,
  });
  final String hostName;
  final int port;
  final bool useWebSocket;
  final List<String> websocketProtocols;

  /// Whether the MQTT TCP connection (Android, iOS, desktop) uses TLS.
  ///
  /// Without TLS the broker credentials and every message delivered over MQTT
  /// travel in clear text, readable by anyone on the same network. Point
  /// [port] at the broker's TLS listener and set this to `true`.
  ///
  /// `null` (the default) keeps the previous behaviour, plain TCP, except on
  /// the standard secure MQTT port 8883 where TLS is used (a plain connection
  /// to that port cannot succeed anyway).
  ///
  /// WebSocket connections ([useWebSocket], and always on web) use the scheme
  /// of [hostName] instead: give a `wss://` URL for TLS.
  final bool? secure;

  /// Whether TLS is used for a TCP connection; see [secure].
  bool get useTls => secure ?? port == 8883;
}
