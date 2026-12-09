part of '../chat_conversations_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// MQTT connection health checks while the user is on the chat list.
mixin IsmChatConversationsMqttHealthCheckMixin on GetxController {
  IsmChatConversationsController get _controller =>
      this as IsmChatConversationsController;

  /// Interval for verifying MQTT while chat list is open.
  static const Duration mqttHealthCheckInterval = Duration(seconds: 30);

  /// Starts periodic MQTT checks (call when chat list mounts / controller inits).
  void startMqttHealthCheckForChatList() {
    stopMqttHealthCheckForChatList();
    unawaited(ensureMqttConnectionForChatList());
    _controller.mqttHealthCheckTimer = Timer.periodic(
      mqttHealthCheckInterval,
      (_) {
        // No network work while backgrounded (battery, OS background
        // limits); the MQTT controller reconnects on resume.
        if (_isAppInBackground) return;
        unawaited(ensureMqttConnectionForChatList());
      },
    );
  }

  bool get _isAppInBackground =>
      Get.isRegistered<IsmChatMqttController>() &&
      Get.find<IsmChatMqttController>().isAppInBackground;

  /// Stops periodic MQTT checks (call when chat list controller disposes).
  void stopMqttHealthCheckForChatList() {
    _controller.mqttHealthCheckTimer?.cancel();
    _controller.mqttHealthCheckTimer = null;
  }

  /// If MQTT is disconnected, reconnects; does nothing when already connected.
  Future<void> ensureMqttConnectionForChatList() async {
    if (!await IsmChatUtility.isNetworkAvailable) return;
    if (!Get.isRegistered<IsmChatMqttController>()) return;
    final mqtt = Get.find<IsmChatMqttController>();
    if (mqtt.connectionState == IsmChatConnectionState.connected) return;
    await mqtt.ensureMqttConnected();
  }
}
