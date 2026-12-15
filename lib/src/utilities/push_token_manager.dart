import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Keeps this device's push token registered with the chat backend for the
/// logged-in user. Internal to the SDK: host apps use the `IsmChat.i` push
/// methods (`registerPushToken`, `unregisterPushToken`, ...).
///
/// Every server change runs through one serial queue, so the server sees
/// them in call order: a token refresh racing the login registration cannot
/// leave the older token behind, and the logout DELETE always lands after a
/// registration that was still in flight.
class IsmChatPushTokenManager {
  IsmChatPushTokenManager({
    IsmChatPushRepository? repository,
    bool Function()? isSessionOpen,
    this.logoutTimeout = const Duration(seconds: 5),
  }) : _repositoryOverride = repository,
       _isSessionOpen = isSessionOpen ?? (() => IsmChatConfig.configInitilized);

  final IsmChatPushRepository? _repositoryOverride;
  final bool Function() _isSessionOpen;

  /// Upper bound on what logout waits for (pending registration + DELETE).
  final Duration logoutTimeout;

  IsmChatPushRepository? _repository;
  IsmChatPushRepository get _repo =>
      _repositoryOverride ?? (_repository ??= IsmChatPushRepository());

  Future<void> _tail = Future<void>.value();

  /// Bumped by every unregister; a registration that completes after one
  /// no longer counts as current.
  int _generation = 0;

  /// What the server holds for this device, as far as this session knows.
  String? _registeredKey;

  String? _inFlightKey;
  Future<bool>? _inFlight;

  /// An APNs device token (64 hex characters). FCM tokens never look like
  /// this; the backend sends through FCM, so an APNs token never delivers.
  static final RegExp _apnsToken = RegExp(r'^[0-9a-fA-F]{64}$');

  /// `android`, `ios` or `web`; `null` on platforms the backend does not
  /// accept.
  static String? get currentPlatform {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => null,
    };
  }

  /// Registers [token] (an FCM registration token) for this device. True
  /// when the server holds it. A call with the same token and app version as
  /// the last successful one in this session sends nothing.
  Future<bool> register(String token, {required String appVersion}) {
    final pushToken = token.trim();
    if (!_isSessionOpen()) {
      IsmChatLog.error(
        'registerPushToken ignored: no active chat session (call IsmChat.i.initialize first)',
      );
      return Future.value(false);
    }
    if (pushToken.isEmpty) {
      IsmChatLog.error('registerPushToken ignored: empty token');
      return Future.value(false);
    }
    if (_apnsToken.hasMatch(pushToken)) {
      IsmChatLog.error(
        'registerPushToken ignored: this is an APNs device token. Pass the FCM token (FirebaseMessaging.instance.getToken()).',
      );
      return Future.value(false);
    }
    final platform = currentPlatform;
    if (platform == null) {
      IsmChatLog.error(
        'registerPushToken ignored: $defaultTargetPlatform is not supported (android, ios and web are)',
      );
      return Future.value(false);
    }
    final config = IsmChatConfig.communicationConfig;
    final deviceId = config.projectConfig.deviceId.trim();
    if (deviceId.isEmpty) {
      IsmChatLog.error(
        'registerPushToken ignored: IsmChatProjectConfig.deviceId is empty',
      );
      return Future.value(false);
    }
    final version = appVersion.trim();
    final key = [
      config.userConfig.userId,
      deviceId,
      pushToken,
      version,
    ].join('\u0000');
    if (key == _registeredKey) return Future.value(true);
    if (key == _inFlightKey && _inFlight != null) return _inFlight!;

    final generation = _generation;
    final future = _enqueue(() async {
      if (generation == _generation && key == _registeredKey) return true;
      final ok = await _repo.registerDeviceToken(
        token: pushToken,
        platform: platform,
        deviceId: deviceId,
        appVersion: version,
        sdkVersion: IsmChatConstants.sdkVersion,
      );
      if (ok && generation == _generation) _registeredKey = key;
      if (!ok) IsmChatLog.error('registerPushToken: the server refused it');
      return ok;
    });
    _inFlightKey = key;
    _inFlight = future;
    unawaited(
      future.whenComplete(() {
        if (identical(_inFlight, future)) {
          _inFlight = null;
          _inFlightKey = null;
        }
      }),
    );
    return future;
  }

  /// Removes this device's token from the server; pushes stop until the
  /// next [register]. True on success.
  Future<bool> unregister() {
    final deviceId = _deviceId;
    if (deviceId == null) return Future.value(false);
    _forgetRegistration();
    return _enqueue(() => _repo.unregisterDeviceToken(deviceId));
  }

  /// Removes the token of every device of the user ("log out of all
  /// devices"). This device included: call [register] again to keep
  /// receiving pushes here.
  Future<bool> unregisterAll() {
    if (!IsmChatConfig.configInitilized) return Future.value(false);
    _forgetRegistration();
    return _enqueue(_repo.unregisterAllDeviceTokens);
  }

  /// The user's registered devices (tokens masked), or `null` on failure.
  Future<List<IsmChatPushDeviceModel>?> devices() async {
    if (!IsmChatConfig.configInitilized) return null;
    return _repo.getDeviceTokens();
  }

  /// Logout path: waits for a registration still in flight, then removes
  /// this device's token. Never throws and never takes longer than
  /// [logoutTimeout], so an offline logout is not held up.
  Future<void> unregisterForLogout() async {
    final deviceId = _deviceId;
    if (deviceId == null) return;
    if (IsmChatConfig.communicationConfig.userConfig.userToken.trim().isEmpty) {
      _forgetRegistration();
      return;
    }
    try {
      final ok = await unregister().timeout(logoutTimeout);
      if (!ok) {
        IsmChatLog.error('logout: removing the push token failed');
      }
    } on TimeoutException {
      IsmChatLog.error(
        'logout: removing the push token took over ${logoutTimeout.inSeconds}s; continuing',
      );
    } catch (e, st) {
      IsmChatLog.error('logout: removing the push token failed: $e', st);
    }
  }

  String? get _deviceId {
    if (!IsmChatConfig.configInitilized) return null;
    final id = IsmChatConfig.communicationConfig.projectConfig.deviceId.trim();
    return id.isEmpty ? null : id;
  }

  void _forgetRegistration() {
    _generation++;
    _registeredKey = null;
    _inFlight = null;
    _inFlightKey = null;
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}
