part of '../isometrik_chat_flutter.dart';

/// Push device-token mixin for [IsmChatDelegate].
///
/// Registers this device's FCM token with the chat backend so chat pushes
/// reach it. The host app registers (after login and on token refresh);
/// `logout()` unregisters on its own. See docs/PUSH_NOTIFICATIONS.md.
mixin IsmChatDelegatePushMixin {
  static final IsmChatPushTokenManager _pushTokens = IsmChatPushTokenManager(
    isSessionOpen: () => IsmChatDelegateNotificationMixin._chatSessionOpen,
  );

  Future<bool> registerPushToken(String token, {required String appVersion}) =>
      _pushTokens.register(token, appVersion: appVersion);

  Future<bool> unregisterPushToken() => _pushTokens.unregister();

  Future<bool> unregisterAllPushTokens() => _pushTokens.unregisterAll();

  Future<List<IsmChatPushDeviceModel>?> getPushDevices() =>
      _pushTokens.devices();

  /// Called by `logout()` while the user token is still configured and
  /// before the shared HTTP client is closed. Never throws.
  Future<void> _unregisterPushForLogout() => _pushTokens.unregisterForLogout();
}
