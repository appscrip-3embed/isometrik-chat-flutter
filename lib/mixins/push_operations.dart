part of '../isometrik_chat_flutter.dart';

/// Push notification device-token operations for [IsmChat].
///
/// The backend sends chat pushes to the FCM token registered for each of the
/// user's devices (there is no FCM topic to subscribe to).
///
/// - After `initialize()` and on every FCM token refresh, the host app calls
///   [registerPushToken].
/// - `logout()` removes this device's token on its own.
///
/// The token is always the **FCM** token, also on iOS (not the APNs device
/// token). See docs/PUSH_NOTIFICATIONS.md.
///
/// ```dart
/// await IsmChat.i.initialize(...);
/// final token = await FirebaseMessaging.instance.getToken();
/// if (token != null) {
///   await IsmChat.i.registerPushToken(token, appVersion: appVersion);
/// }
/// FirebaseMessaging.instance.onTokenRefresh.listen(
///   (token) => IsmChat.i.registerPushToken(token, appVersion: appVersion),
/// );
/// ```
mixin IsmChatPushOperationsMixin {
  /// Gets the delegate instance.
  IsmChatDelegate get _delegate =>
      (this as dynamic)._delegate as IsmChatDelegate;

  /// Registers this device's FCM [token] for the logged-in user
  /// (`POST /chat/push/device-token`). Call it after `initialize()` (every
  /// app start) and whenever FCM reports a new token (`onTokenRefresh`).
  ///
  /// Platform (`android`, `ios`, `web`), `deviceId`
  /// ([IsmChatProjectConfig.deviceId]) and `sdkVersion` are added by the SDK.
  /// [appVersion] is the host app's version (for example from
  /// `package_info_plus`).
  ///
  /// Returns true when the server holds the token. Repeating a call with the
  /// same token sends nothing. Returns false without a request when no
  /// session is open, the token is empty or an APNs token, or `deviceId` is
  /// empty.
  Future<bool> registerPushToken(String token, {required String appVersion}) =>
      _delegate.registerPushToken(token, appVersion: appVersion);

  /// Removes this device's token (`DELETE /chat/push/device-token`) while
  /// staying logged in, for example when the user turns chat notifications
  /// off. `logout()` already does this; there is no need to call it there.
  Future<bool> unregisterPushToken() => _delegate.unregisterPushToken();

  /// Removes the token of every device of the user
  /// (`DELETE /chat/push/device-tokens`), this one included. For "log out of
  /// all devices": call it, then `logout()`.
  Future<bool> unregisterAllPushTokens() => _delegate.unregisterAllPushTokens();

  /// The user's devices registered for push (`GET /chat/push/device-tokens`),
  /// tokens masked, for a devices list in settings. `null` when the request
  /// failed. [IsmChatPushDeviceModel.isCurrentDevice] marks this device.
  Future<List<IsmChatPushDeviceModel>?> getPushDevices() =>
      _delegate.getPushDevices();
}
